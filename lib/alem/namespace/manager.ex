defmodule Alem.Namespace.Manager do
  @moduledoc """
  Namespace Manager - Per-User Coordination Process
  ==================================================

  Each user gets ONE Manager process that coordinates all their services.
  The Manager is registered globally via Horde, so it can be found from
  any node in the cluster.

  ## Responsibilities

  1. **Lifecycle Management**: Start/stop all user services
  2. **Service Coordination**: Route requests to appropriate services
  3. **Resource Tracking**: Monitor resource usage per namespace
  4. **Configuration**: Store user-specific settings
  5. **Health Monitoring**: Track health of all namespace services

  ## State

  The Manager maintains:
  - User configuration
  - References to all started services
  - Resource usage metrics
  - Health status

  ## Supervision

  The Manager is started under Horde.DynamicSupervisor, which means:
  - Automatic distribution across cluster
  - Automatic restart on failure
  - Automatic migration when nodes die
  """

  use GenServer
  require Logger

  alias Alem.Namespace.{Registry, DataRouter, AgentCoordinator, PipelineManager}

  @type user_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :services,
    :started_at,
    :resource_usage,
    :health_status
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  @doc """
  Start a namespace manager for a user.
  """
  def start(user_id, opts \\ []) do
    config = build_config(user_id, opts)

    child_spec = %{
      id: {:namespace_manager, user_id},
      start: {__MODULE__, :start_link, [user_id, config]},
      restart: :transient
    }

    case Horde.DynamicSupervisor.start_child(Alem.Namespace.Supervisor, child_spec) do
      {:ok, pid} -> {:ok, pid}
      {:error, {:already_started, pid}} -> {:ok, pid}
      error -> error
    end
  end

  @doc """
  Start the GenServer (called by supervisor).
  """
  def start_link(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: via(user_id))
  end

  @doc """
  Stop a namespace.
  """
  def stop(user_id) do
    case whereis(user_id) do
      nil -> {:error, :not_found}
      pid -> GenServer.stop(pid, :normal)
    end
  end

  @doc """
  Check if a namespace exists.
  """
  def exists?(user_id) do
    whereis(user_id) != nil
  end

  @doc """
  Get the PID of a namespace manager.
  """
  def whereis(user_id) do
    case Horde.Registry.lookup(Alem.Namespace.Registry, {:manager, user_id}) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  @doc """
  Get namespace status.
  """
  def status(user_id) do
    case whereis(user_id) do
      nil -> {:error, :not_found}
      pid -> GenServer.call(pid, :status)
    end
  end

  @doc """
  Get namespace configuration.
  """
  def get_config(user_id) do
    GenServer.call(via(user_id), :get_config)
  end

  @doc """
  Update namespace configuration.
  """
  def update_config(user_id, config) do
    GenServer.call(via(user_id), {:update_config, config})
  end

  @doc """
  Get resource usage.
  """
  def resource_usage(user_id) do
    GenServer.call(via(user_id), :resource_usage)
  end

  # Via tuple for Horde registry
  defp via(user_id) do
    {:via, Horde.Registry, {Alem.Namespace.Registry, {:manager, user_id}}}
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[Namespace:#{user_id}] Starting namespace manager")

    # Initialize state
    state = %__MODULE__{
      user_id: user_id,
      config: config,
      services: %{},
      started_at: DateTime.utc_now(),
      resource_usage: %{
        documents: 0,
        vectors: 0,
        storage_bytes: 0,
        queries_today: 0
      },
      health_status: :starting
    }

    # Async initialization to not block supervision tree
    send(self(), :initialize)

    {:ok, state}
  end

  @impl true
  def handle_info(:initialize, state) do
    Logger.info("[Namespace:#{state.user_id}] Initializing services")

    # Initialize storage paths
    :ok = initialize_storage(state.user_id, state.config)

    # Start core services
    services = start_core_services(state.user_id, state.config)

    # Schedule health checks
    schedule_health_check()

    new_state = %{state |
      services: services,
      health_status: :healthy
    }

    Logger.info("[Namespace:#{state.user_id}] Initialization complete")

    {:noreply, new_state}
  end

  @impl true
  def handle_info(:health_check, state) do
    new_state = perform_health_check(state)
    schedule_health_check()
    {:noreply, new_state}
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, reason}, state) do
    # A monitored service died
    {service_name, _} = Enum.find(state.services, fn {_, {p, _}} -> p == pid end) || {nil, nil}

    if service_name do
      Logger.warn("[Namespace:#{state.user_id}] Service #{service_name} died: #{inspect(reason)}")

      # Restart the service
      new_services = restart_service(state.user_id, service_name, state.services, state.config)
      {:noreply, %{state | services: new_services}}
    else
      {:noreply, state}
    end
  end

  @impl true
  def handle_call(:status, _from, state) do
    status = %{
      user_id: state.user_id,
      started_at: state.started_at,
      health_status: state.health_status,
      services: format_services(state.services),
      resource_usage: state.resource_usage,
      config: sanitize_config(state.config),
      node: Node.self()
    }
    {:reply, {:ok, status}, state}
  end

  @impl true
  def handle_call(:get_config, _from, state) do
    {:reply, {:ok, state.config}, state}
  end

  @impl true
  def handle_call({:update_config, new_config}, _from, state) do
    merged_config = Map.merge(state.config, new_config)
    {:reply, :ok, %{state | config: merged_config}}
  end

  @impl true
  def handle_call(:resource_usage, _from, state) do
    # Calculate current resource usage
    usage = calculate_resource_usage(state)
    {:reply, {:ok, usage}, %{state | resource_usage: usage}}
  end

  @impl true
  def terminate(reason, state) do
    Logger.info("[Namespace:#{state.user_id}] Shutting down: #{inspect(reason)}")

    # Stop all services
    Enum.each(state.services, fn {name, {pid, _ref}} ->
      Logger.debug("[Namespace:#{state.user_id}] Stopping #{name}")
      if Process.alive?(pid), do: GenServer.stop(pid, :shutdown)
    end)

    :ok
  end

  # ===========================================================================
  # Private Functions
  # ===========================================================================

  defp build_config(user_id, opts) do
    defaults = %{
      # Storage configuration
      storage: %{
        s3_bucket: Application.get_env(:alem, :s3_bucket, "alem-data"),
        s3_prefix: "namespaces/#{user_id}/",
        couchdb_database: "alem_#{user_id}",
        postgres_schema: "public"  # All users share schema, filter by user_id
      },

      # Agent configuration
      agents: %{
        ingestion: %{enabled: true, concurrency: 2},
        embedding: %{enabled: true, concurrency: 4, batch_size: 10},
        query: %{enabled: true, concurrency: 2},
        knowledge_graph: %{enabled: true}
      },

      # Pipeline configuration
      pipelines: %{
        ingestion: %{enabled: true, concurrency: 4},
        query: %{enabled: true, concurrency: 2}
      },

      # Resource limits
      limits: %{
        max_documents: 10_000,
        max_storage_gb: 10,
        max_queries_per_day: 1_000,
        max_concurrent_agents: 5
      },

      # AI configuration
      ai: %{
        embedding_model: "text-embedding-3-small",
        llm_model: "claude-sonnet-4-20250514",
        chunk_size: 1000,
        chunk_overlap: 200
      }
    }

    # Merge with provided options
    deep_merge(defaults, Enum.into(opts, %{}))
  end

  defp initialize_storage(user_id, config) do
    Logger.debug("[Namespace:#{user_id}] Initializing storage backends")

    # Ensure S3 prefix exists (bucket should already exist)
    ensure_s3_prefix(config.storage.s3_bucket, config.storage.s3_prefix)

    # Ensure CouchDB database exists
    ensure_couchdb_database(config.storage.couchdb_database)

    # PostgreSQL doesn't need initialization (uses user_id column)

    :ok
  end

  defp start_core_services(user_id, config) do
    services = %{}

    # Start Data Router
    services = if config.agents.ingestion.enabled do
      case DataRouter.start(user_id, config) do
        {:ok, pid} ->
          ref = Process.monitor(pid)
          Map.put(services, :data_router, {pid, ref})
        _ ->
          services
      end
    else
      services
    end

    # Start Agent Coordinator
    services = case AgentCoordinator.start(user_id, config) do
      {:ok, pid} ->
        ref = Process.monitor(pid)
        Map.put(services, :agent_coordinator, {pid, ref})
      _ ->
        services
    end

    # Start Pipeline Manager
    services = case PipelineManager.start(user_id, config) do
      {:ok, pid} ->
        ref = Process.monitor(pid)
        Map.put(services, :pipeline_manager, {pid, ref})
      _ ->
        services
    end

    services
  end

  defp restart_service(user_id, service_name, services, config) do
    Logger.info("[Namespace:#{user_id}] Restarting service: #{service_name}")

    result = case service_name do
      :data_router -> DataRouter.start(user_id, config)
      :agent_coordinator -> AgentCoordinator.start(user_id, config)
      :pipeline_manager -> PipelineManager.start(user_id, config)
      _ -> {:error, :unknown_service}
    end

    case result do
      {:ok, pid} ->
        ref = Process.monitor(pid)
        Map.put(services, service_name, {pid, ref})
      _ ->
        Map.delete(services, service_name)
    end
  end

  defp perform_health_check(state) do
    # Check all services
    service_health = Enum.map(state.services, fn {name, {pid, _ref}} ->
      alive = Process.alive?(pid)
      {name, if(alive, do: :healthy, else: :dead)}
    end)

    # Determine overall health
    all_healthy = Enum.all?(service_health, fn {_, status} -> status == :healthy end)
    health_status = if all_healthy, do: :healthy, else: :degraded

    %{state | health_status: health_status}
  end

  defp schedule_health_check do
    Process.send_after(self(), :health_check, 30_000)  # Every 30 seconds
  end

  defp format_services(services) do
    Enum.map(services, fn {name, {pid, _ref}} ->
      %{
        name: name,
        pid: inspect(pid),
        alive: Process.alive?(pid),
        node: node(pid)
      }
    end)
  end

  defp sanitize_config(config) do
    # Remove sensitive data from config for status response
    config
    |> Map.delete(:secrets)
    |> Map.delete(:api_keys)
  end

  defp calculate_resource_usage(state) do
    # TODO: Implement actual resource calculation
    state.resource_usage
  end

  defp ensure_s3_prefix(_bucket, _prefix) do
    # S3 doesn't need prefix creation - objects create paths automatically
    :ok
  end

  defp ensure_couchdb_database(database_name) do
    # TODO: Create CouchDB database if not exists
    Logger.debug("Would create CouchDB database: #{database_name}")
    :ok
  end

  defp deep_merge(left, right) when is_map(left) and is_map(right) do
    Map.merge(left, right, fn _k, v1, v2 ->
      if is_map(v1) and is_map(v2), do: deep_merge(v1, v2), else: v2
    end)
  end
end
