defmodule Alem.Namespace.AgentCoordinator do
  @moduledoc """
  Agent Coordinator - Orchestrating Agentic AI Processes
  =======================================================

  The Agent Coordinator manages multiple AI agents that work together
  to build and maintain a user's knowledge base.

  ## Agent Types

  ```
  ┌─────────────────────────────────────────────────────────────────────────┐
  │                        Agent Coordinator                                 │
  │                                                                          │
  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐         │
  │  │   Ingestion     │  │   Embedding     │  │   Query         │         │
  │  │     Agent       │  │     Agent       │  │   Agent         │         │
  │  │                 │  │                 │  │                 │         │
  │  │ Responsibilities│  │ Responsibilities│  │ Responsibilities│         │
  │  │ • Parse docs    │  │ • Chunk text    │  │ • Parse query   │         │
  │  │ • Extract text  │  │ • Generate      │  │ • Retrieve      │         │
  │  │ • Detect type   │  │   embeddings    │  │   context       │         │
  │  │ • Extract       │  │ • Store vectors │  │ • Synthesize    │         │
  │  │   metadata      │  │ • Update index  │  │   answer        │         │
  │  └─────────────────┘  └─────────────────┘  └─────────────────┘         │
  │                                                                          │
  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐         │
  │  │   Knowledge     │  │   Analysis      │  │   Summary       │         │
  │  │   Graph Agent   │  │     Agent       │  │     Agent       │         │
  │  │                 │  │                 │  │                 │         │
  │  │ Responsibilities│  │ Responsibilities│  │ Responsibilities│         │
  │  │ • Build graph   │  │ • Compare docs  │  │ • Generate      │         │
  │  │ • Extract       │  │ • Find patterns │  │   summaries     │         │
  │  │   entities      │  │ • Detect        │  │ • Extract key   │         │
  │  │ • Find          │  │   anomalies     │  │   points        │         │
  │  │   relationships │  │ • Trend         │  │ • Create        │         │
  │  │ • Infer         │  │   analysis      │  │   briefs        │         │
  │  │   connections   │  │                 │  │                 │         │
  │  └─────────────────┘  └─────────────────┘  └─────────────────┘         │
  │                                                                          │
  └─────────────────────────────────────────────────────────────────────────┘
  ```

  ## Agent Communication

  Agents communicate through:
  1. **Direct messages**: For immediate requests
  2. **PubSub**: For broadcast events
  3. **Shared state**: Via namespace registry
  4. **Task queues**: For async operations via Oban

  ## Usage

      # Start an agent
      AgentCoordinator.start_agent("user_123", :query_agent)

      # Send a task
      AgentCoordinator.send_task("user_123", :query_agent, {:query, "What is...?"})

      # Query with full RAG pipeline
      AgentCoordinator.query("user_123", "What are our vendor terms?")
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.Namespace.Agents.{IngestionAgent, EmbeddingAgent, QueryAgent, KnowledgeGraphAgent}

  @type user_id :: String.t()
  @type agent_type :: :ingestion | :embedding | :query | :knowledge_graph | :analysis | :summary

  defstruct [
    :user_id,
    :config,
    :agents,
    :pending_tasks,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  @doc """
  Start the agent coordinator for a user namespace.
  """
  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :agent_coordinator))
  end

  @doc """
  Start a specific agent.
  """
  def start_agent(user_id, agent_type, opts \\ []) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      {:start_agent, agent_type, opts}
    )
  end

  @doc """
  Stop a specific agent.
  """
  def stop_agent(user_id, agent_type) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      {:stop_agent, agent_type}
    )
  end

  @doc """
  Send a task to an agent.
  """
  def send_task(user_id, agent_type, task) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      {:send_task, agent_type, task}
    )
  end

  @doc """
  Execute a RAG query through the full pipeline.

  ## Process

  1. Parse and understand the query
  2. Generate query embedding
  3. Retrieve relevant chunks from vector store
  4. Fetch full context from document store
  5. Synthesize answer using LLM

  ## Options

  - `:top_k` - Number of chunks to retrieve (default: 5)
  - `:temperature` - LLM temperature (default: 0.7)
  - `:include_sources` - Include source citations (default: true)
  """
  def query(user_id, question, opts \\ []) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      {:query, question, opts},
      60_000  # 60 second timeout for LLM calls
    )
  end

  @doc """
  Get status of all agents.
  """
  def status(user_id) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      :status
    )
  end

  @doc """
  Coordinate a multi-agent task.
  """
  def coordinate(user_id, task_type, params) do
    GenServer.call(
      Registry.lookup!(user_id, :agent_coordinator),
      {:coordinate, task_type, params}
    )
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[AgentCoordinator:#{user_id}] Starting agent coordinator")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      agents: %{},
      pending_tasks: %{},
      stats: %{
        queries_processed: 0,
        tasks_completed: 0,
        errors: 0
      }
    }

    # Start default agents
    send(self(), :start_default_agents)

    {:ok, state}
  end

  @impl true
  def handle_info(:start_default_agents, state) do
    agents = %{}

    # Start enabled agents based on config
    agents = if state.config.agents.ingestion.enabled do
      case start_agent_process(state.user_id, :ingestion, state.config) do
        {:ok, pid} -> Map.put(agents, :ingestion, monitor_agent(pid))
        _ -> agents
      end
    else
      agents
    end

    agents = if state.config.agents.embedding.enabled do
      case start_agent_process(state.user_id, :embedding, state.config) do
        {:ok, pid} -> Map.put(agents, :embedding, monitor_agent(pid))
        _ -> agents
      end
    else
      agents
    end

    agents = if state.config.agents.query.enabled do
      case start_agent_process(state.user_id, :query, state.config) do
        {:ok, pid} -> Map.put(agents, :query, monitor_agent(pid))
        _ -> agents
      end
    else
      agents
    end

    agents = if state.config.agents.knowledge_graph.enabled do
      case start_agent_process(state.user_id, :knowledge_graph, state.config) do
        {:ok, pid} -> Map.put(agents, :knowledge_graph, monitor_agent(pid))
        _ -> agents
      end
    else
      agents
    end

    {:noreply, %{state | agents: agents}}
  end

  @impl true
  def handle_info({:DOWN, ref, :process, _pid, reason}, state) do
    # Find which agent died
    case Enum.find(state.agents, fn {_type, {_pid, r}} -> r == ref end) do
      {agent_type, _} ->
        Logger.warn("[AgentCoordinator:#{state.user_id}] Agent #{agent_type} died: #{inspect(reason)}")

        # Restart the agent
        new_agents = case start_agent_process(state.user_id, agent_type, state.config) do
          {:ok, pid} -> Map.put(state.agents, agent_type, monitor_agent(pid))
          _ -> Map.delete(state.agents, agent_type)
        end

        {:noreply, %{state | agents: new_agents}}

      nil ->
        {:noreply, state}
    end
  end

  @impl true
  def handle_call({:start_agent, agent_type, opts}, _from, state) do
    case start_agent_process(state.user_id, agent_type, Map.merge(state.config, Enum.into(opts, %{}))) do
      {:ok, pid} ->
        new_agents = Map.put(state.agents, agent_type, monitor_agent(pid))
        {:reply, {:ok, pid}, %{state | agents: new_agents}}

      error ->
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:stop_agent, agent_type}, _from, state) do
    case Map.get(state.agents, agent_type) do
      {pid, ref} ->
        Process.demonitor(ref, [:flush])
        GenServer.stop(pid, :normal)
        new_agents = Map.delete(state.agents, agent_type)
        {:reply, :ok, %{state | agents: new_agents}}

      nil ->
        {:reply, {:error, :not_found}, state}
    end
  end

  @impl true
  def handle_call({:send_task, agent_type, task}, _from, state) do
    case Map.get(state.agents, agent_type) do
      {pid, _ref} ->
        result = GenServer.call(pid, task)
        {:reply, result, state}

      nil ->
        {:reply, {:error, :agent_not_running}, state}
    end
  end

  @impl true
  def handle_call({:query, question, opts}, _from, state) do
    result = execute_query_pipeline(state, question, opts)

    new_stats = case result do
      {:ok, _} -> %{state.stats | queries_processed: state.stats.queries_processed + 1}
      {:error, _} -> %{state.stats | errors: state.stats.errors + 1}
    end

    {:reply, result, %{state | stats: new_stats}}
  end

  @impl true
  def handle_call(:status, _from, state) do
    agent_statuses = Enum.map(state.agents, fn {type, {pid, _ref}} ->
      {type, %{
        pid: inspect(pid),
        alive: Process.alive?(pid),
        node: node(pid)
      }}
    end) |> Enum.into(%{})

    status = %{
      user_id: state.user_id,
      agents: agent_statuses,
      stats: state.stats,
      pending_tasks: map_size(state.pending_tasks)
    }

    {:reply, {:ok, status}, state}
  end

  @impl true
  def handle_call({:coordinate, task_type, params}, _from, state) do
    result = execute_coordinated_task(state, task_type, params)
    {:reply, result, state}
  end

  # ===========================================================================
  # Private Implementation
  # ===========================================================================

  defp start_agent_process(user_id, agent_type, config) do
    module = agent_module(agent_type)
    module.start(user_id, config)
  end

  defp agent_module(:ingestion), do: IngestionAgent
  defp agent_module(:embedding), do: EmbeddingAgent
  defp agent_module(:query), do: QueryAgent
  defp agent_module(:knowledge_graph), do: KnowledgeGraphAgent
  defp agent_module(type), do: raise "Unknown agent type: #{type}"

  defp monitor_agent(pid) do
    ref = Process.monitor(pid)
    {pid, ref}
  end

  defp execute_query_pipeline(state, question, opts) do
    top_k = Keyword.get(opts, :top_k, 5)
    include_sources = Keyword.get(opts, :include_sources, true)

    with # Step 1: Get query agent
         {:ok, query_agent} <- get_agent(state, :query),

         # Step 2: Parse and understand the query
         {:ok, parsed_query} <- call_agent(query_agent, {:parse_query, question}),

         # Step 3: Get embedding agent
         {:ok, embedding_agent} <- get_agent(state, :embedding),

         # Step 4: Generate query embedding
         {:ok, query_embedding} <- call_agent(embedding_agent, {:embed_text, parsed_query.query_text}),

         # Step 5: Retrieve relevant chunks
         {:ok, chunks} <- retrieve_chunks(state.user_id, query_embedding, top_k),

         # Step 6: Synthesize answer
         {:ok, answer} <- call_agent(query_agent, {:synthesize, question, chunks})
    do
      response = %{
        answer: answer.text,
        confidence: answer.confidence,
        sources: if(include_sources, do: format_sources(chunks), else: []),
        metadata: %{
          chunks_retrieved: length(chunks),
          model: state.config.ai.llm_model,
          processed_at: DateTime.utc_now()
        }
      }

      {:ok, response}
    end
  end

  defp get_agent(state, type) do
    case Map.get(state.agents, type) do
      {pid, _ref} when is_pid(pid) -> {:ok, pid}
      nil -> {:error, {:agent_not_available, type}}
    end
  end

  defp call_agent(pid, message) do
    try do
      GenServer.call(pid, message, 30_000)
    catch
      :exit, reason -> {:error, {:agent_error, reason}}
    end
  end

  defp retrieve_chunks(user_id, embedding, top_k) do
    # Query vector store for similar chunks
    case Alem.Storage.VectorStore.search(user_id, embedding, %{limit: top_k}) do
      {:ok, results} ->
        # Enrich with document metadata
        chunks = Enum.map(results, fn result ->
          doc_meta = get_document_metadata(user_id, result.document_id)
          Map.merge(result, %{document: doc_meta})
        end)
        {:ok, chunks}

      error -> error
    end
  end

  defp get_document_metadata(user_id, document_id) do
    case Alem.Namespace.DataRouter.get_document(user_id, document_id) do
      {:ok, doc} -> %{filename: doc["filename"], type: doc["content_type"]}
      _ -> %{}
    end
  end

  defp format_sources(chunks) do
    chunks
    |> Enum.map(fn chunk ->
      %{
        document_id: chunk.document_id,
        filename: chunk.document[:filename],
        chunk_id: chunk.chunk_id,
        text: String.slice(chunk.text, 0, 200) <> "...",
        score: chunk.score
      }
    end)
    |> Enum.uniq_by(fn s -> s.document_id end)
  end

  defp execute_coordinated_task(state, task_type, params) do
    case task_type do
      :full_reindex ->
        # Coordinate reindexing across all agents
        coordinate_reindex(state, params)

      :build_knowledge_graph ->
        # Build/update knowledge graph
        coordinate_knowledge_graph(state, params)

      :analyze_corpus ->
        # Run analysis across all documents
        coordinate_analysis(state, params)

      _ ->
        {:error, :unknown_task_type}
    end
  end

  defp coordinate_reindex(state, _params) do
    Logger.info("[AgentCoordinator:#{state.user_id}] Starting full reindex")

    # This would be a complex multi-step process
    # For now, queue the job
    %{user_id: state.user_id, task: :full_reindex}
    |> Alem.Workers.CoordinatedTask.new()
    |> Oban.insert()

    {:ok, :queued}
  end

  defp coordinate_knowledge_graph(state, _params) do
    case get_agent(state, :knowledge_graph) do
      {:ok, agent} ->
        call_agent(agent, :rebuild_graph)
      error -> error
    end
  end

  defp coordinate_analysis(state, params) do
    # Queue analysis job
    %{user_id: state.user_id, task: :analyze_corpus, params: params}
    |> Alem.Workers.CoordinatedTask.new()
    |> Oban.insert()

    {:ok, :queued}
  end
end
