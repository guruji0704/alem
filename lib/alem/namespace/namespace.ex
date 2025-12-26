defmodule Alem.Namespace do
  @moduledoc """
  User Namespace Management System
  =================================

  This module provides the foundation for user-isolated data coordination
  and agentic AI process management.

  ## Concept

  A "namespace" is a logical container for a user that provides:

  1. **Isolated Storage Paths**: Each user has their own prefix in every storage backend
  2. **Service Registry**: All user processes are registered with user-prefixed names
  3. **Resource Coordination**: Pipelines, agents, and jobs are scoped to the user
  4. **Unified Data Access**: Single interface to query across all storage backends

  ## Architecture

  ```
  User "alice"
      │
      └── Namespace Manager (GenServer)
              │
              ├── Data Router
              │     ├── S3: alice/documents/
              │     ├── CouchDB: alice_knowledge
              │     ├── PostgreSQL: user_id = "alice"
              │     └── VectorDB: namespace = "alice"
              │
              ├── Agent Coordinator
              │     ├── Ingestion Agent
              │     ├── Embedding Agent
              │     ├── Query Agent
              │     └── Knowledge Graph Agent
              │
              └── Pipeline Manager
                    ├── Ingestion Pipeline
                    └── Query Pipeline
  ```

  ## Usage

      # Start a namespace for a user
      {:ok, _pid} = Alem.Namespace.start("user_123")

      # Access services within namespace
      Alem.Namespace.ingest_document("user_123", document)
      Alem.Namespace.query("user_123", "What are our vendor contracts?")

      # Get namespace status
      Alem.Namespace.status("user_123")
  """

  alias Alem.Namespace.{Manager, Registry, DataRouter, AgentCoordinator}

  @type user_id :: String.t()
  @type namespace_ref :: {:namespace, user_id()}

  # ===========================================================================
  # Public API
  # ===========================================================================

  @doc """
  Start a namespace for a user.

  This creates:
  - A Namespace Manager process
  - Storage paths in all backends
  - Registers the namespace in Horde

  ## Example

      {:ok, pid} = Alem.Namespace.start("user_123")
  """
  def start(user_id, opts \\ []) do
    Manager.start(user_id, opts)
  end

  @doc """
  Stop a user's namespace and all associated processes.
  """
  def stop(user_id) do
    Manager.stop(user_id)
  end

  @doc """
  Check if a namespace exists and is running.
  """
  def exists?(user_id) do
    Manager.exists?(user_id)
  end

  @doc """
  Get the status of a namespace including all services.
  """
  def status(user_id) do
    Manager.status(user_id)
  end

  @doc """
  Ensure a namespace is started (idempotent).
  """
  def ensure_started(user_id, opts \\ []) do
    if exists?(user_id) do
      {:ok, Manager.whereis(user_id)}
    else
      start(user_id, opts)
    end
  end

  # ===========================================================================
  # Data Operations
  # ===========================================================================

  @doc """
  Ingest a document into the user's knowledge base.

  This triggers the full pipeline:
  1. Store raw document in object storage
  2. Extract text and metadata
  3. Chunk and generate embeddings
  4. Store in vector database
  5. Update knowledge graph

  ## Example

      Alem.Namespace.ingest_document("user_123", %{
        filename: "contract.pdf",
        content: binary_data,
        metadata: %{type: "contract", vendor: "Acme"}
      })
  """
  def ingest_document(user_id, document) do
    ensure_started(user_id)
    DataRouter.ingest(user_id, document)
  end

  @doc """
  Query the user's knowledge base using RAG.

  ## Example

      {:ok, response} = Alem.Namespace.query("user_123",
        "What are the payment terms in our Acme contract?",
        top_k: 5
      )
  """
  def query(user_id, question, opts \\ []) do
    ensure_started(user_id)
    AgentCoordinator.query(user_id, question, opts)
  end

  @doc """
  List all documents in a user's namespace.
  """
  def list_documents(user_id, opts \\ []) do
    DataRouter.list_documents(user_id, opts)
  end

  @doc """
  Get a specific document by ID.
  """
  def get_document(user_id, document_id) do
    DataRouter.get_document(user_id, document_id)
  end

  @doc """
  Delete a document and all its derived data.
  """
  def delete_document(user_id, document_id) do
    DataRouter.delete_document(user_id, document_id)
  end

  @doc """
  Sync data from external sources.
  """
  def sync(user_id, source, opts \\ []) do
    DataRouter.sync(user_id, source, opts)
  end

  # ===========================================================================
  # Agent Operations
  # ===========================================================================

  @doc """
  Start a specific agent for a user.
  """
  def start_agent(user_id, agent_type, opts \\ []) do
    AgentCoordinator.start_agent(user_id, agent_type, opts)
  end

  @doc """
  Stop a specific agent.
  """
  def stop_agent(user_id, agent_type) do
    AgentCoordinator.stop_agent(user_id, agent_type)
  end

  @doc """
  Send a task to an agent.
  """
  def agent_task(user_id, agent_type, task) do
    AgentCoordinator.send_task(user_id, agent_type, task)
  end

  # ===========================================================================
  # Service Registry Helpers
  # ===========================================================================

  @doc """
  Register a service under a user's namespace.

  ## Example

      Alem.Namespace.register_service("user_123", :custom_agent, self())
  """
  def register_service(user_id, service_name, pid \\ self()) do
    Registry.register(user_id, service_name, pid)
  end

  @doc """
  Lookup a service in a user's namespace.
  """
  def lookup_service(user_id, service_name) do
    Registry.lookup(user_id, service_name)
  end

  @doc """
  List all services in a user's namespace.
  """
  def list_services(user_id) do
    Registry.list(user_id)
  end

  # ===========================================================================
  # Namespace Configuration
  # ===========================================================================

  @doc """
  Get namespace configuration.
  """
  def get_config(user_id) do
    Manager.get_config(user_id)
  end

  @doc """
  Update namespace configuration.
  """
  def update_config(user_id, config) do
    Manager.update_config(user_id, config)
  end

  @doc """
  Get resource usage for a namespace.
  """
  def resource_usage(user_id) do
    Manager.resource_usage(user_id)
  end
end
