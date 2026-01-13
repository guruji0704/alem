defmodule Alem.Namespace.DataRouter do
  @moduledoc """
  Data Router with CAS (Content-Addressable Storage) support.
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.Storage.{ObjectStore, DocumentStore, RelationalStore}
  alias Alem.CAS.{HashCalculator, Deduplicator}

  defstruct [
    :user_id,
    :tenant_id,
    :config,
    :storage_config,
    :stats
  ]

  # Client API

  def start(user_id, tenant_id, config) do
    name = Registry.via(user_id, :data_router)
    GenServer.start_link(__MODULE__, {user_id, tenant_id, config}, name: name)
  end

  def ingest(user_id, document) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:ingest, document}, 30_000)
  end

  def list_documents(user_id, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:list_documents, opts})
  end

  def get_document(user_id, document_id, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:get_document, document_id, opts})
  end

  def delete_document(user_id, document_id) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:delete_document, document_id})
  end

  def search(user_id, query, opts \\ []) do
    GenServer.call(Registry.lookup!(user_id, :data_router), {:search, query, opts})
  end

  def stats(user_id) do
    GenServer.call(Registry.lookup!(user_id, :data_router), :stats)
  end

  # GenServer Implementation

  @impl true
  def init({user_id, tenant_id, config}) do
    Logger.info("[DataRouter:#{tenant_id}/#{user_id}] Starting data router with CAS")

    database_name = "alem_#{tenant_id}_#{String.slice(user_id, 0..7)}"
    DocumentStore.ensure_database(database_name)

    state = %__MODULE__{
      user_id: user_id,
      tenant_id: tenant_id,
      config: config,
      storage_config: Map.merge(config.storage, %{
        couchdb_database: database_name,
        s3_prefix: "cas/#{tenant_id}/"
      }),
      stats: %{
        documents_ingested: 0,
        bytes_stored: 0,
        bytes_saved_by_dedup: 0,
        last_sync: nil
      }
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:ingest, document}, _from, state) do
    case do_ingest_with_cas(state, document) do
      {:ok, doc_id, deduplicated, bytes_saved} ->
        new_stats = %{state.stats |
          documents_ingested: state.stats.documents_ingested + 1,
          bytes_stored: state.stats.bytes_stored + byte_size(document.content),
          bytes_saved_by_dedup: state.stats.bytes_saved_by_dedup + bytes_saved
        }

        {:reply, {:ok, doc_id, deduplicated}, %{state | stats: new_stats}}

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
  def handle_call({:search, query, opts}, _from, state) do
    result = do_search(state, query, opts)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, {:ok, state.stats}, state}
  end

  # Private Implementation with CAS

  defp do_ingest_with_cas(state, document) do
    user_id = state.user_id
    tenant_id = state.tenant_id
    doc_id = UUID.uuid4()

    Logger.info("[DataRouter:#{tenant_id}/#{user_id}] Starting CAS ingestion for #{document.filename}")

    # Calculate content hash
    content_hash = HashCalculator.calculate_hash(document.content)
    file_size = byte_size(document.content)

    # Check for deduplication
    case Deduplicator.find_existing(tenant_id, content_hash) do
      {:ok, existing_doc} ->
        # Deduplicated - reuse existing storage
        Logger.info("[DataRouter:#{tenant_id}/#{user_id}] ✅ Deduplication hit! Saved #{file_size} bytes")

        # Increment reference count
        Deduplicator.increment_reference_count(content_hash)

        # Create new document record with same storage_key
        create_deduplicated_record(state, doc_id, document, content_hash, existing_doc.storage_key, file_size)
        {:ok, doc_id, true, file_size}

      :not_found ->
        # New content - upload to S3
        Logger.info("[DataRouter:#{tenant_id}/#{user_id}] New content, uploading...")

       case store_new_content(state, document, content_hash, file_size) do
          {:ok, storage_key} ->
            create_document_record(state, doc_id, document, content_hash, storage_key, file_size)
            {:ok, doc_id, false, 0}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp store_new_content(state, document, content_hash, file_size) do
    bucket = Application.get_env(:alem, :file_storage)[:bucket]

    # CAS path: cas/{tenant}/{prefix}/{hash}/{filename}
    prefix = String.slice(content_hash, 0, 2)
    storage_key = "cas/#{state.tenant_id}/#{prefix}/#{content_hash}/#{document.filename}"

    case ObjectStore.put(bucket, storage_key, document.content, %{
      content_type: document[:content_type] || "application/octet-stream",
      metadata: %{
        "tenant_id" => state.tenant_id,
        "content_hash" => content_hash,
        "original_filename" => document.filename,
        "file_size" => file_size
      }
    }) do
      :ok -> {:ok, storage_key}
      error -> error
    end
  end

  defp create_document_record(state, doc_id, document, content_hash, storage_key, file_size) do
    doc = %{
      "_id" => doc_id,
      "type" => "document",
      "tenant_id" => state.tenant_id,
      "user_id" => state.user_id,
      "filename" => document.filename,
      "content_type" => document[:content_type],
      "content_hash" => content_hash,
      "storage_key" => storage_key,
      "file_size_bytes" => file_size,
      "reference_count" => 1,
      "extracted_text" => extract_text(document),
      "metadata" => document[:metadata] || %{},
      "status" => "completed",
      "created_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "updated_at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    DocumentStore.put(state.storage_config.couchdb_database, doc)

    # Also store in PostgreSQL for search
    RelationalStore.insert(:documents, %{
      id: doc_id,
      tenant_id: state.tenant_id,
      user_id: state.user_id,
      filename: document.filename,
      content_type: document[:content_type],
      content_hash: content_hash,
      storage_key: storage_key,
      file_size_bytes: file_size,
      text_content: extract_text(document),
      metadata: document[:metadata] || %{},
      status: "completed",
      reference_count: 1,
      inserted_at: DateTime.utc_now(),
      updated_at: DateTime.utc_now()
    })
  end

  defp create_deduplicated_record(state, doc_id, document, content_hash, storage_key, file_size) do
    # Same as create_document_record but with existing storage_key
    create_document_record(state, doc_id, document, content_hash, storage_key, file_size)
  end

  defp extract_text(document) do
    case document[:content_type] do
      "text/plain" -> document.content
      "text/" <> _ -> document.content
      _ -> ""
    end
  end

  defp do_list_documents(state, opts) do
    RelationalStore.list(:documents, %{
      tenant_id: state.tenant_id,
      user_id: state.user_id,
      limit: opts[:limit] || 100,
      offset: opts[:offset] || 0
    })
  end

  defp do_get_document(state, document_id, opts) do
    db = state.storage_config.couchdb_database

    case DocumentStore.get(db, document_id) do
      {:ok, doc} ->
        if doc["tenant_id"] != state.tenant_id do
          {:error, :unauthorized}
        else
          doc = if opts[:include_content] do
            bucket = Application.get_env(:alem, :file_storage)[:bucket]
            case ObjectStore.get(bucket, doc["storage_key"]) do
              {:ok, content} -> Map.put(doc, "raw_content", content)
              _ -> doc
            end
          else
            doc
          end

          {:ok, doc}
        end

      error -> error
    end
  end

  defp do_delete_document(state, document_id) do
    db = state.storage_config.couchdb_database
    bucket = Application.get_env(:alem, :file_storage)[:bucket]

    with {:ok, doc} <- DocumentStore.get(db, document_id),
         :ok <- verify_tenant(doc["tenant_id"], state.tenant_id),
         {:ok, delete_action, _} <- Deduplicator.decrement_reference_count(document_id) do

      # Delete from CouchDB
      DocumentStore.delete(db, document_id, doc["_rev"])

      # Delete from PostgreSQL
      RelationalStore.delete(:documents, document_id)

      # Only delete from S3 if no other references
      if delete_action == :delete_physical do
        ObjectStore.delete(bucket, doc["storage_key"])
        Logger.info("[DataRouter] Deleted physical file: #{doc["storage_key"]}")
      else
        Logger.info("[DataRouter] Kept physical file (other references exist)")
      end

      Logger.info("[DataRouter:#{state.tenant_id}/#{state.user_id}] ✅ Deleted document #{document_id}")
      :ok
    end
  end

  defp verify_tenant(doc_tenant_id, state_tenant_id) when doc_tenant_id == state_tenant_id, do: :ok
  defp verify_tenant(_, _), do: {:error, :unauthorized}

  defp do_search(state, query, opts) do
    RelationalStore.search(:documents, query, %{
      tenant_id: state.tenant_id,
      user_id: state.user_id,
      limit: opts[:limit] || 20
    })
  end
end
