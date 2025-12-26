defmodule Alem.Namespace.PipelineManager do
  @moduledoc """
  Pipeline Manager - Broadway/GenStage Coordination
  ==================================================

  The Pipeline Manager coordinates data processing pipelines using
  Broadway for high-throughput, fault-tolerant stream processing.

  ## Pipelines

  1. **Ingestion Pipeline**: Process incoming documents
  2. **Embedding Pipeline**: Generate and store embeddings
  3. **Query Pipeline**: Handle RAG queries
  4. **Sync Pipeline**: Synchronize from external sources

  ## Broadway Benefits

  - **Backpressure**: Automatically handle load spikes
  - **Batching**: Efficient batch processing for APIs
  - **Fault Tolerance**: Automatic retries and recovery
  - **Concurrency**: Controlled parallel processing

  ## Architecture

  ```
  ┌─────────────────────────────────────────────────────────────────────────┐
  │                        Pipeline Manager                                  │
  │                                                                          │
  │  ┌───────────────────────────────────────────────────────────────────┐ │
  │  │                    Ingestion Pipeline (Broadway)                   │ │
  │  │                                                                    │ │
  │  │  [Producer]       [Processor]        [Batcher]      [Consumer]    │ │
  │  │                                                                    │ │
  │  │  S3 Events  ───►  Extract    ───►    Batch     ───►  Store       │ │
  │  │  Oban Jobs        Parse              by 10          CouchDB       │ │
  │  │                   Normalize                         PostgreSQL    │ │
  │  │                                                                    │ │
  │  └───────────────────────────────────────────────────────────────────┘ │
  │                                                                          │
  │  ┌───────────────────────────────────────────────────────────────────┐ │
  │  │                    Embedding Pipeline (Broadway)                   │ │
  │  │                                                                    │ │
  │  │  [Producer]       [Processor]        [Batcher]      [Consumer]    │ │
  │  │                                                                    │ │
  │  │  Document   ───►  Chunk      ───►    Batch     ───►  Store       │ │
  │  │  Queue            Text               by 100         Vectors       │ │
  │  │                                      (API calls)                   │ │
  │  │                                                                    │ │
  │  └───────────────────────────────────────────────────────────────────┘ │
  │                                                                          │
  └─────────────────────────────────────────────────────────────────────────┘
  ```
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry

  @type user_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :pipelines,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :pipeline_manager))
  end

  @doc """
  Start a specific pipeline.
  """
  def start_pipeline(user_id, pipeline_name, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :pipeline_manager), {:start_pipeline, pipeline_name, opts})
  end

  @doc """
  Stop a specific pipeline.
  """
  def stop_pipeline(user_id, pipeline_name) do
    GenServer.call(Registry.lookup!(user_id, :pipeline_manager), {:stop_pipeline, pipeline_name})
  end

  @doc """
  Push a message to a pipeline.
  """
  def push(user_id, pipeline_name, message) do
    GenServer.call(Registry.lookup!(user_id, :pipeline_manager), {:push, pipeline_name, message})
  end

  @doc """
  Get pipeline status.
  """
  def status(user_id) do
    GenServer.call(Registry.lookup!(user_id, :pipeline_manager), :status)
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[PipelineManager:#{user_id}] Starting pipeline manager")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      pipelines: %{},
      stats: %{
        messages_processed: 0,
        errors: 0
      }
    }

    # Start default pipelines
    send(self(), :start_default_pipelines)

    {:ok, state}
  end

  @impl true
  def handle_info(:start_default_pipelines, state) do
    pipelines = %{}

    # Start ingestion pipeline if enabled
    pipelines = if state.config.pipelines.ingestion.enabled do
      case start_ingestion_pipeline(state) do
        {:ok, pid} -> Map.put(pipelines, :ingestion, pid)
        _ -> pipelines
      end
    else
      pipelines
    end

    # Start embedding pipeline if enabled
    pipelines = if state.config.pipelines[:embedding][:enabled] do
      case start_embedding_pipeline(state) do
        {:ok, pid} -> Map.put(pipelines, :embedding, pid)
        _ -> pipelines
      end
    else
      pipelines
    end

    {:noreply, %{state | pipelines: pipelines}}
  end

  @impl true
  def handle_call({:start_pipeline, pipeline_name, opts}, _from, state) do
    result = case pipeline_name do
      :ingestion -> start_ingestion_pipeline(state, opts)
      :embedding -> start_embedding_pipeline(state, opts)
      :query -> start_query_pipeline(state, opts)
      _ -> {:error, :unknown_pipeline}
    end

    case result do
      {:ok, pid} ->
        new_pipelines = Map.put(state.pipelines, pipeline_name, pid)
        {:reply, {:ok, pid}, %{state | pipelines: new_pipelines}}
      error ->
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:stop_pipeline, pipeline_name}, _from, state) do
    case Map.get(state.pipelines, pipeline_name) do
      nil ->
        {:reply, {:error, :not_found}, state}
      pid ->
        Broadway.stop(pid)
        new_pipelines = Map.delete(state.pipelines, pipeline_name)
        {:reply, :ok, %{state | pipelines: new_pipelines}}
    end
  end

  @impl true
  def handle_call({:push, pipeline_name, message}, _from, state) do
    case Map.get(state.pipelines, pipeline_name) do
      nil ->
        {:reply, {:error, :pipeline_not_running}, state}
      _pid ->
        # Push to the producer
        producer_name = pipeline_producer_name(state.user_id, pipeline_name)
        Alem.Namespace.Pipelines.Producer.push(producer_name, message)
        {:reply, :ok, state}
    end
  end

  @impl true
  def handle_call(:status, _from, state) do
    pipeline_status = Enum.map(state.pipelines, fn {name, pid} ->
      {name, %{
        pid: inspect(pid),
        alive: Process.alive?(pid)
      }}
    end) |> Enum.into(%{})

    {:reply, {:ok, %{pipelines: pipeline_status, stats: state.stats}}, state}
  end

  # ===========================================================================
  # Pipeline Starters
  # ===========================================================================

  defp start_ingestion_pipeline(state, opts \\ []) do
    user_id = state.user_id
    concurrency = opts[:concurrency] || state.config.pipelines.ingestion.concurrency

    pipeline_name = pipeline_name(user_id, :ingestion)
    producer_name = pipeline_producer_name(user_id, :ingestion)

    # Start the producer first
    {:ok, _producer} = Alem.Namespace.Pipelines.Producer.start_link(name: producer_name)

    Broadway.start_link(Alem.Namespace.Pipelines.IngestionPipeline,
      name: pipeline_name,
      context: %{user_id: user_id, config: state.config},
      producer: [
        module: {Alem.Namespace.Pipelines.Producer, []},
        transformer: {__MODULE__, :transform_ingestion, []},
        concurrency: 1
      ],
      processors: [
        default: [
          concurrency: concurrency,
          max_demand: 10
        ]
      ],
      batchers: [
        store: [
          concurrency: 2,
          batch_size: 10,
          batch_timeout: 1000
        ]
      ]
    )
  end

  defp start_embedding_pipeline(state, opts \\ []) do
    user_id = state.user_id
    concurrency = opts[:concurrency] || state.config.agents.embedding.concurrency
    batch_size = opts[:batch_size] || state.config.agents.embedding.batch_size

    pipeline_name = pipeline_name(user_id, :embedding)
    producer_name = pipeline_producer_name(user_id, :embedding)

    {:ok, _producer} = Alem.Namespace.Pipelines.Producer.start_link(name: producer_name)

    Broadway.start_link(Alem.Namespace.Pipelines.EmbeddingPipeline,
      name: pipeline_name,
      context: %{user_id: user_id, config: state.config},
      producer: [
        module: {Alem.Namespace.Pipelines.Producer, []},
        concurrency: 1
      ],
      processors: [
        default: [
          concurrency: concurrency,
          max_demand: 5
        ]
      ],
      batchers: [
        embed: [
          concurrency: 2,
          batch_size: batch_size,
          batch_timeout: 2000
        ]
      ]
    )
  end

  defp start_query_pipeline(state, opts \\ []) do
    user_id = state.user_id
    concurrency = opts[:concurrency] || state.config.pipelines.query.concurrency

    pipeline_name = pipeline_name(user_id, :query)
    producer_name = pipeline_producer_name(user_id, :query)

    {:ok, _producer} = Alem.Namespace.Pipelines.Producer.start_link(name: producer_name)

    Broadway.start_link(Alem.Namespace.Pipelines.QueryPipeline,
      name: pipeline_name,
      context: %{user_id: user_id, config: state.config},
      producer: [
        module: {Alem.Namespace.Pipelines.Producer, []},
        concurrency: 1
      ],
      processors: [
        default: [
          concurrency: concurrency,
          max_demand: 5
        ]
      ]
    )
  end

  # ===========================================================================
  # Helpers
  # ===========================================================================

  defp pipeline_name(user_id, pipeline_type) do
    :"pipeline_#{user_id}_#{pipeline_type}"
  end

  defp pipeline_producer_name(user_id, pipeline_type) do
    :"producer_#{user_id}_#{pipeline_type}"
  end

  def transform_ingestion(event, _opts) do
    %Broadway.Message{
      data: event,
      acknowledger: {Broadway.NoopAcknowledger, nil, nil}
    }
  end
end
