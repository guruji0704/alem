defmodule Alem.CAS.StorageManager do
  @moduledoc """
  Manages content-addressable storage with deduplication.
  """

  require Logger
  alias Alem.Repo
  alias Alem.Schemas.Document
  alias Alem.CAS.{HashCalculator, Deduplicator}
  alias Alem.Storage.ObjectStore

  @doc """
  Store file with CAS deduplication.

  Returns: {:ok, document} | {:error, reason}
  """
  def store_file(tenant_id, user_id, upload, opts \\ []) do
    # Step 1: Calculate content hash
    content_hash = HashCalculator.calculate_hash_from_upload(upload)

    Logger.info("[CAS] Calculated hash: #{content_hash} for #{upload.filename}")

    # Step 2: Check if content already exists (deduplication)
    case Deduplicator.find_existing(tenant_id, content_hash) do
      {:ok, existing_doc} ->
        # Content exists - create reference, don't upload again
        Logger.info("[CAS] ✅ Deduplication hit! Reusing existing content")
        create_document_reference(tenant_id, user_id, upload, content_hash, existing_doc.storage_key)

      :not_found ->
        # New content - upload to S3
        Logger.info("[CAS] New content, uploading to S3")
        upload_new_content(tenant_id, user_id, upload, content_hash, opts)
    end
  end

  defp upload_new_content(tenant_id, user_id, upload, content_hash, opts) do
    # Generate storage key based on hash (CAS principle)
    storage_key = generate_storage_key(tenant_id, content_hash, upload.filename)

    # Read file content
    content = File.read!(upload.path)
    file_size = byte_size(content)

    # Upload to S3
    bucket = Application.get_env(:alem, :file_storage)[:bucket]

    case ObjectStore.put(bucket, storage_key, content, %{
      content_type: upload.content_type || "application/octet-stream",
      metadata: %{
        "tenant_id" => tenant_id,
        "content_hash" => content_hash,
        "original_filename" => upload.filename
      }
    }) do
      :ok ->
        # Create database record
        create_document_record(tenant_id, user_id, upload, content_hash, storage_key, file_size, opts)

      {:error, reason} ->
        Logger.error("[CAS] Failed to upload to S3: #{inspect(reason)}")
        {:error, :upload_failed}
    end
  end

  defp create_document_record(tenant_id, user_id, upload, content_hash, storage_key, file_size, opts) do
    attrs = %{
      tenant_id: tenant_id,
      user_id: user_id,
      filename: upload.filename,
      content_type: upload.content_type,
      file_size_bytes: file_size,
      content_hash: content_hash,
      storage_key: storage_key,
      metadata: opts[:metadata] || %{},
      status: "completed",
      reference_count: 1
    }

    %Document{}
    |> Document.changeset(attrs)
    |> Repo.insert()
  end

  defp create_document_reference(tenant_id, user_id, upload, content_hash, storage_key) do
    # Increment reference count on existing document
    Deduplicator.increment_reference_count(content_hash)

    # Create new document record (different filename, same content)
    create_document_record(tenant_id, user_id, upload, content_hash, storage_key, 0, [])
  end

  defp generate_storage_key(tenant_id, content_hash, filename) do
    # CAS path: cas/{tenant_id}/{first_2_chars_of_hash}/{hash}/{filename}
    prefix = String.slice(content_hash, 0, 2)
    "cas/#{tenant_id}/#{prefix}/#{content_hash}/#{filename}"
  end
end
