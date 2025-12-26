defmodule Alem.Namespace.Registry do
  @moduledoc """
  Distributed Service Registry for User Namespaces
  =================================================

  This module wraps Horde.Registry to provide namespace-scoped
  service registration and discovery.

  ## Naming Convention

  All services are registered with a composite key:

      {:user, user_id, service_name}

  Examples:
  - `{:user, "alice", :manager}` - Alice's namespace manager
  - `{:user, "alice", :ingestion_agent}` - Alice's ingestion agent
  - `{:user, "alice", :query_pipeline}` - Alice's query pipeline

  ## Why Horde Registry?

  1. **Cluster-wide**: Register on Node A, find from Node B
  2. **CRDT-based**: Eventually consistent, partition tolerant
  3. **Automatic cleanup**: Dead processes are unregistered
  4. **Metadata support**: Attach metadata to registrations

  ## Usage

      # Register a service
      Alem.Namespace.Registry.register("alice", :my_agent, self(), %{type: :agent})

      # Find a service
      case Alem.Namespace.Registry.lookup("alice", :my_agent) do
        {:ok, pid} -> send(pid, :hello)
        :error -> Logger.warn("Agent not found")
      end

      # Via tuple for GenServer
      GenServer.start_link(MyAgent, [], name: Alem.Namespace.Registry.via("alice", :my_agent))
  """

  require Logger

  @registry Alem.Namespace.HordeRegistry

  # ===========================================================================
  # Registry Management
  # ===========================================================================

  @doc """
  Child spec for the Horde Registry.
  """
  def child_spec(_opts) do
    %{
      id: @registry,
      start: {Horde.Registry, :start_link, [
        [
          name: @registry,
          keys: :unique,
          members: :auto
        ]
      ]},
      type: :supervisor
    }
  end

  @doc """
  Update cluster membership (call when nodes join/leave).
  """
  def set_members(members) do
    Horde.Cluster.set_members(@registry, members)
  end

  # ===========================================================================
  # Registration
  # ===========================================================================

  @doc """
  Register a service under a user's namespace.

  ## Parameters

  - `user_id`: The user's ID
  - `service_name`: Atom identifying the service type
  - `pid`: Process to register (defaults to self())
  - `metadata`: Optional metadata map

  ## Examples

      # Register current process
      :ok = Registry.register("alice", :query_agent)

      # Register with metadata
      :ok = Registry.register("alice", :embedding_agent, self(), %{
        model: "text-embedding-3-small",
        started_at: DateTime.utc_now()
      })
  """
  def register(user_id, service_name, pid \\ self(), metadata \\ %{}) do
    key = make_key(user_id, service_name)

    case Horde.Registry.register(@registry, key, metadata) do
      {:ok, _} ->
        Logger.debug("[Registry] Registered #{inspect(key)} -> #{inspect(pid)}")
        :ok
      {:error, {:already_registered, _}} ->
        {:error, :already_registered}
    end
  end

  @doc """
  Unregister a service.
  """
  def unregister(user_id, service_name) do
    key = make_key(user_id, service_name)
    Horde.Registry.unregister(@registry, key)
  end

  # ===========================================================================
  # Lookup
  # ===========================================================================

  @doc """
  Look up a service by user and name.

  Returns `{:ok, pid}` or `:error` if not found.
  """
  def lookup(user_id, service_name) do
    key = make_key(user_id, service_name)

    case Horde.Registry.lookup(@registry, key) do
      [{pid, _metadata}] -> {:ok, pid}
      [] -> :error
    end
  end

  @doc """
  Look up a service and return with metadata.
  """
  def lookup_with_meta(user_id, service_name) do
    key = make_key(user_id, service_name)

    case Horde.Registry.lookup(@registry, key) do
      [{pid, metadata}] -> {:ok, pid, metadata}
      [] -> :error
    end
  end

  @doc """
  Look up a service, raising if not found.
  """
  def lookup!(user_id, service_name) do
    case lookup(user_id, service_name) do
      {:ok, pid} -> pid
      :error -> raise "Service not found: #{user_id}/#{service_name}"
    end
  end

  @doc """
  Check if a service is registered.
  """
  def registered?(user_id, service_name) do
    lookup(user_id, service_name) != :error
  end

  # ===========================================================================
  # Listing
  # ===========================================================================

  @doc """
  List all services for a user.
  """
  def list(user_id) do
    # Select all keys matching {:user, user_id, _}
    pattern = [{{:user, user_id, :"$1"}, :"$2", :"$3"}, [], [{{:"$1", :"$2", :"$3"}}]}

    Horde.Registry.select(@registry, [pattern])
    |> Enum.map(fn {service_name, pid, metadata} ->
      %{
        service: service_name,
        pid: pid,
        metadata: metadata,
        node: node(pid),
        alive: Process.alive?(pid)
      }
    end)
  end

  @doc """
  List all registered namespaces.
  """
  def list_namespaces do
    # Select all manager registrations
    pattern = [{{:manager, :"$1"}, :"$2", :_}, [], [{{:"$1", :"$2"}}]}

    Horde.Registry.select(@registry, [pattern])
    |> Enum.map(fn {user_id, pid} ->
      %{user_id: user_id, manager_pid: pid, node: node(pid)}
    end)
  end

  @doc """
  Count services for a user.
  """
  def count(user_id) do
    list(user_id) |> length()
  end

  @doc """
  Get all services of a specific type across all users.
  """
  def find_by_type(service_name) do
    # Select all keys matching {:user, _, service_name}
    pattern = [{{:user, :"$1", service_name}, :"$2", :"$3"}, [], [{{:"$1", :"$2", :"$3"}}]}

    Horde.Registry.select(@registry, [pattern])
    |> Enum.map(fn {user_id, pid, metadata} ->
      %{user_id: user_id, pid: pid, metadata: metadata}
    end)
  end

  # ===========================================================================
  # Via Tuple (for GenServer naming)
  # ===========================================================================

  @doc """
  Create a via tuple for use in GenServer start_link.

  ## Example

      defmodule MyAgent do
        use GenServer

        def start_link(user_id) do
          GenServer.start_link(__MODULE__, user_id,
            name: Alem.Namespace.Registry.via(user_id, :my_agent)
          )
        end
      end
  """
  def via(user_id, service_name, metadata \\ %{}) do
    {:via, Horde.Registry, {@registry, make_key(user_id, service_name), metadata}}
  end

  @doc """
  Create a key for the registry.
  """
  def make_key(user_id, service_name) do
    {:user, user_id, service_name}
  end

  # ===========================================================================
  # Service Groups
  # ===========================================================================

  @doc """
  Register a service in a named group.

  Groups allow you to broadcast to all services of a type.
  """
  def join_group(user_id, group_name, pid \\ self()) do
    key = {:group, group_name, user_id}
    Horde.Registry.register(@registry, key, %{joined_at: DateTime.utc_now()})
  end

  @doc """
  Get all members of a group.
  """
  def group_members(group_name) do
    pattern = [{{:group, group_name, :"$1"}, :"$2", :_}, [], [{{:"$1", :"$2"}}]}

    Horde.Registry.select(@registry, [pattern])
    |> Enum.map(fn {user_id, pid} -> {user_id, pid} end)
  end

  @doc """
  Broadcast a message to all members of a group.
  """
  def broadcast_to_group(group_name, message) do
    group_members(group_name)
    |> Enum.each(fn {_user_id, pid} ->
      if Process.alive?(pid), do: send(pid, message)
    end)
  end

  # ===========================================================================
  # Debugging
  # ===========================================================================

  @doc """
  Get registry statistics.
  """
  def stats do
    %{
      total_registrations: Horde.Registry.count(@registry),
      namespaces: list_namespaces() |> length(),
      members: Horde.Cluster.members(@registry)
    }
  end

  @doc """
  Dump all registrations (for debugging).
  """
  def dump do
    Horde.Registry.select(@registry, [{{:"$1", :"$2", :"$3"}, [], [{{:"$1", :"$2", :"$3"}}]}])
  end
end
