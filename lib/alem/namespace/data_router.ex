defmodule Alem.Namespace.DataRouter do
  @moduledoc """
  Data Router - Multi-Backend Storage Coordination
  =================================================

  The Data Router is responsible for:

  1. **Routing data** to appropriate storage backends
  2. **Maintaining consistency** across storage systems
  3. **Providing unified queries** across all backends
  4. **Managing data lifecycle** (create, update, delete, sync)

  ## Storage Backends

  ```
  ┌─────────────────────────────────────────────────────────────────┐
  │                      Data Router                                 │
  │                                                                  │
  │  ingest(document) ─────────────────────────────────────────────┐│
  │         │                                                       ││
  │         ├──► Object Storage (S3/Minio)                         ││
  │         │     • Raw files (PDF, DOCX, images)                  ││
  │         │     • Path: {bucket}/{user_id}/documents/{id}        ││
  │         │                                                       ││
  │         ├──► CouchDB                                           ││
  │         │     • Document metadata                               ││
  │         │     • Extracted text content                          ││
  │         │     • JSON structure for flexible queries             ││
  │         │     • Database: alem_{user_id}                        ││
  │         │                                                       ││
  │         ├──► PostgreSQL                                         ││
  │         │     • Relational metadata                             ││
  │         │     • User records, permissions                       ││
  │         │     • Full-text search indices                        ││
  │         │     • Filter: WHERE user_id = ?                       ││
  │         │                                                       ││
  │         └──► Vector Database (pgvector)                        ││
  │               • Chunk embeddings                                ││
  │               • Semantic search                                 ││
  │               • Filter: WHERE namespace = ?                     ││
  │                                                                  │
  └─────────────────────────────────────────────────────────────────┘
  ```

  ## Data Flow

  1. **Ingest**: Raw file → S3 → Extract → CouchDB → Chunk → Vectors
  2. **Query**: Parse → Embed → Vector Search → Fetch Context → Synthesize
  3. **Sync**: External source → DataRouter → All backends
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.Storage.{ObjectStore, DocumentStore, RelationalStore, VectorStore}

  @type user_id :: String.t()
  @type document_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :storage_config,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  @doc """
  Start the data router for a user namespace.
  """
  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :data_router))
  end

  @doc """
  Ingest a document into the namespace.

  ## Parameters

  - `user_id`: User's namespace
  - `document`: Map containing:
    - `:filename` - Original filename
    - `:content` - Binary content or file path
    - `:content_type` - MIME type
    - `:metadata` - Optional metadata map

  ## Process

  1. Generate document ID
  2. Store raw file in object storage
  3. Extract text and metadata
  4. Store document record in CouchDB
  5. Create PostgreSQL record for search
  6. Queue embedding generation (async)

  ## Example

      {:ok, doc_id} = DataRouter.ingest("user_123", %{
        filename: "contract.pdf",
        content: File.read!("contract.pdf"),
        content_type: "application/pdf",
        metadata: %{type: "contract", vendor: "Acme Corp"}
      })
  """
  def ingest(user_id, document) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:ingest, document}, 30_000)
  end

  @doc """
  List documents in a namespace.

  ## Options

  - `:limit` - Max results (default: 100)
  - `:offset` - Pagination offset
  - `:type` - Filter by document type
  - `:search` - Full-text search query
  - `:since` - Only documents updated after this datetime
  """
  def list_documents(user_id, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:list_documents, opts})
  end

  @doc """
  Get a document by ID.

  Returns document metadata from CouchDB, with optional content from S3.
  """
  def get_document(user_id, document_id, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:get_document, document_id, opts})
  end

  @doc """
  Delete a document and all derived data.
  """
  def delete_document(user_id, document_id) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:delete_document, document_id})
  end

  @doc """
  Update document metadata.
  """
  def update_document(user_id, document_id, updates) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:update_document, document_id, updates})
  end

  @doc """
  Sync data from an external source.

  ## Sources

  - `:s3` - Sync from S3 bucket
  - `:drive` - Google Drive
  - `:sharepoint` - Microsoft SharePoint
  - `:notion` - Notion workspace
  """
  def sync(user_id, source, opts \\ []) do
    GenServer.cast(Registry.lookup!(user_id, :data_router), {:sync, source, opts})
  end

  @doc """
  Search documents using full-text and semantic search.
  """
  def search(user_id, query, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:search, query, opts})
  end

  @doc """
  Get storage statistics for a namespace.
  """
  def stats(user_id) do
    GenServer.call(Registry.lookup!(user_id, :data_router), :stats)
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[DataRouter:#{user_id}] Starting data router")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      storage_config: config.storage,
      stats: %{
        documents_ingested: 0,
        bytes_stored: 0,
        vectors_created: 0,
        last_sync: nil
      }
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:ingest, document}, _from, state) do
    case do_ingest(state, document) do
      {:ok, doc_id} ->
        new_stats = %{state.stats |
          documents_ingested: state.stats.documents_ingested + 1,
          bytes_stored: state.stats.bytes_stored + byte_size(document.content)
        }
        {:reply, {:ok, doc_id}, %{state | stats: new_stats}}

      {:error, reason} = error ->
        Logger.error("[DataRouter:#{state.user_id}] Ingest failed: #{inspect(reason)}")
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:list_documents, opts}, _from, state) do
    result = do_list_documents(state, opts)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:get_document, document_id, opts}, _from, state) do
    result = do_get_document(state, document_id, opts)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:delete_document, document_id}, _from, state) do
    result = do_delete_document(state, document_id)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:update_document, document_id, updates}, _from, state) do
    result = do_update_document(state, document_id, updates)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:search, query, opts}, _from, state) do
    result = do_search(state, query, opts)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, {:ok, state.stats}, state}
  end

  @impl true
  def handle_cast({:sync, source, opts}, state) do
    # Async sync operation
    Task.start(fn -> do_sync(state, source, opts) end)
    {:noreply, %{state | stats: %{state.stats | last_sync: DateTime.utc_now()}}}
  end

  # ===========================================================================
  # Private Implementation
  # ===========================================================================

  defp do_ingest(state, document) do
    user_id = state.user_id
    doc_id = generate_document_id()

    with :ok <- validate_document(document),
         # Step 1: Store raw file in object storage
         {:ok, object_key} <- store_raw_file(state, doc_id, document),

         # Step 2: Extract text and metadata
         {:ok, extracted} <- extract_content(document),

         # Step 3: Store in CouchDB
         {:ok, _couch_rev} <- store_document_record(state, doc_id, document, extracted, object_key),

         # Step 4: Create PostgreSQL record
         {:ok, _pg_record} <- create_search_record(state, doc_id, document, extracted),

         # Step 5: Queue embedding generation
         :ok <- queue_embedding_job(user_id, doc_id, extracted)
    do
      Logger.info("[DataRouter:#{user_id}] Ingested document #{doc_id}")
      {:ok, doc_id}
    end
  end

  defp validate_document(%{filename: f, content: c}) when is_binary(f) and is_binary(c) do
    :ok
  end
  defp validate_document(_), do: {:error, :invalid_document}

  defp store_raw_file(state, doc_id, document) do
    bucket = state.storage_config.s3_bucket
    prefix = state.storage_config.s3_prefix

    key = "#{prefix}documents/#{doc_id}/#{document.filename}"

    case ObjectStore.put(bucket, key, document.content, %{
      content_type: document[:content_type] || "application/octet-stream",
      metadata: %{"original_filename" => document.filename}
    }) do
      :ok -> {:ok, key}
      error -> error
    end
  end

  defp extract_content(document) do
    # TODO: Implement actual extraction based on content type
    # For now, return placeholder
    {:ok, %{
      text: "Extracted text content would go here",
      metadata: %{
        page_count: 1,
        word_count: 100,
        language: "en"
      }
    }}
  end

  defp store_document_record(state, doc_id, document, extracted, object_key) do
    db = state.storage_config.couchdb_database

    doc = %{
      "_id" => doc_id,
      "type" => "document",
      "user_id" => state.user_id,
      "filename" => document.filename,
      "content_type" => document[:content_type],
      "object_key" => object_key,
      "extracted_text" => extracted.text,
      "metadata" => Map.merge(document[:metadata] || %{}, extracted.metadata),
      "status" => "processing",
      "created_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "updated_at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    DocumentStore.put(db, doc)
  end

  defp create_search_record(state, doc_id, document, extracted) do
    RelationalStore.insert(:documents, %{
      id: doc_id,
      user_id: state.user_id,
      filename: document.filename,
      content_type: document[:content_type],
      text_content: extracted.text,
      metadata: document[:metadata] || %{},
      status: "processing",
      inserted_at: DateTime.utc_now(),
      updated_at: DateTime.utc_now()
    })
  end

  defp queue_embedding_job(user_id, doc_id, extracted) do
    # Queue Oban job for async embedding generation
    %{
      user_id: user_id,
      document_id: doc_id,
      text: extracted.text
    }
    |> Alem.Workers.GenerateEmbeddings.new()
    |> Oban.insert()

    :ok
  end

  defp do_list_documents(state, opts) do
    limit = Keyword.get(opts, :limit, 100)
    offset = Keyword.get(opts, :offset, 0)

    # Query from CouchDB (flexible JSON queries)
    db = state.storage_config.couchdb_database

    query = %{
      "selector" => %{
        "type" => "document",
        "user_id" => state.user_id
      },
      "limit" => limit,
      "skip" => offset,
      "sort" => [%{"created_at" => "desc"}]
    }

    # Add filters
    query = if opts[:type] do
      put_in(query, ["selector", "metadata", "type"], opts[:type])
    else
      query
    end

    DocumentStore.find(db, query)
  end

  defp do_get_document(state, document_id, opts) do
    db = state.storage_config.couchdb_database

    case DocumentStore.get(db, document_id) do
      {:ok, doc} ->
        # Optionally fetch raw content
        doc = if opts[:include_content] do
          case ObjectStore.get(state.storage_config.s3_bucket, doc["object_key"]) do
            {:ok, content} -> Map.put(doc, "raw_content", content)
            _ -> doc
          end
        else
          doc
        end

        {:ok, doc}

      error -> error
    end
  end

  defp do_delete_document(state, document_id) do
    db = state.storage_config.couchdb_database
    bucket = state.storage_config.s3_bucket

    # Get document to find object key
    with {:ok, doc} <- DocumentStore.get(db, document_id),
         # Delete from S3
         :ok <- ObjectStore.delete(bucket, doc["object_key"]),
         # Delete from CouchDB
         :ok <- DocumentStore.delete(db, document_id, doc["_rev"]),
         # Delete from PostgreSQL
         :ok <- RelationalStore.delete(:documents, document_id),
         # Delete vectors
         :ok <- VectorStore.delete_by_document(state.user_id, document_id)
    do
      Logger.info("[DataRouter:#{state.user_id}] Deleted document #{document_id}")
      :ok
    end
  end

  defp do_update_document(state, document_id, updates) do
    db = state.storage_config.couchdb_database

    with {:ok, doc} <- DocumentStore.get(db, document_id) do
      updated_doc = doc
      |> Map.merge(updates)
      |> Map.put("updated_at", DateTime.utc_now() |> DateTime.to_iso8601())

      DocumentStore.put(db, updated_doc)
    end
  end

  defp do_search(state, query, opts) do
    # Hybrid search: Full-text + Semantic

    # 1. Full-text search in PostgreSQL
    text_results = RelationalStore.search(:documents, query, %{
      user_id: state.user_id,
      limit: opts[:limit] || 20
    })

    # 2. Semantic search in vector store
    vector_results = VectorStore.search(state.user_id, query, %{
      limit: opts[:limit] || 20,
      threshold: opts[:threshold] || 0.7
    })

    # 3. Merge and rank results
    merge_search_results(text_results, vector_results)
  end

  defp do_sync(state, source, opts) do
    Logger.info("[DataRouter:#{state.user_id}] Syncing from #{source}")

    case source do
      :s3 -> sync_from_s3(state, opts)
      :drive -> sync_from_drive(state, opts)
      _ -> {:error, :unsupported_source}
    end
  end

  defp sync_from_s3(state, opts) do
    bucket = opts[:bucket] || state.storage_config.s3_bucket
    prefix = opts[:prefix] || ""

    # List objects and ingest new ones
    case ObjectStore.list(bucket, prefix) do
      {:ok, objects} ->
        Enum.each(objects, fn object ->
          unless document_exists?(state, object.key) do
            # Queue ingest job
            %{user_id: state.user_id, source: :s3, key: object.key, bucket: bucket}
            |> Alem.Workers.IngestFromSource.new()
            |> Oban.insert()
          end
        end)
        :ok

      error -> error
    end
  end

  defp sync_from_drive(_state, _opts) do
    # TODO: Implement Google Drive sync
    {:error, :not_implemented}
  end

  defp merge_search_results(text_results, vector_results) do
    # Simple merge - in production, use RRF or other ranking
    all_results = text_results ++ vector_results

    all_results
    |> Enum.uniq_by(fn r -> r.document_id end)
    |> Enum.sort_by(fn r -> r.score end, :desc)
    |> Enum.take(20)
  end

  defp document_exists?(state, object_key) do
    db = state.storage_config.couchdb_database

    query = %{
      "selector" => %{
        "object_key" => object_key
      },
      "limit" => 1
    }

    case DocumentStore.find(db, query) do
      {:ok, [_|_]} -> true
      _ -> false
    end
  end

  defp generate_document_id do
    "doc_" <> (:crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false))
  end
end
