defmodule AlemWeb.UploadController do
  use AlemWeb, :controller
  require Logger
  alias Alem.CAS.StorageManager
  alias Alem.Storage.RelationalStore

  def create(conn, %{"file" => upload} = params) do
    tenant_id = conn.assigns[:tenant_id]
    user_id = conn.assigns[:user_id]
    metadata = parse_metadata(params["metadata"])

    case StorageManager.store_file(tenant_id, user_id, upload, metadata: metadata) do
      {:ok, document} ->
        json(conn, %{
          success: true,
          document: %{
            id: document.id,
            filename: document.filename,
            content_hash: document.content_hash,
            size_bytes: document.file_size_bytes,
            deduplicated: document.reference_count > 1,
            uploaded_at: document.inserted_at
          }
        })

      {:error, reason} ->
        conn
        |> put_status(:bad_request)
        |> json(%{success: false, error: "Upload failed", reason: inspect(reason)})
    end
  end

  def list(conn, params) do
    tenant_id = conn.assigns[:tenant_id]
    user_id = conn.assigns[:user_id]

    limit = String.to_integer(params["limit"] || "100")
    offset = String.to_integer(params["offset"] || "0")

    # RelationalStore.list always returns {:ok, list}, never {:error, ...}
    {:ok, documents} = RelationalStore.list(:documents, %{
      tenant_id: tenant_id,
      user_id: user_id,
      limit: limit,
      offset: offset
    })

    json(conn, %{
      success: true,
      documents: Enum.map(documents, &format_document/1)
    })
  end

  def show(conn, %{"id" => doc_id}) do
    case RelationalStore.get(:documents, doc_id) do
      {:ok, document} ->
        if document.tenant_id == conn.assigns[:tenant_id] do
          json(conn, %{success: true, document: format_document(document)})
        else
          conn |> put_status(:forbidden) |> json(%{error: "Unauthorized"})
        end
      {:error, :not_found} ->
        conn |> put_status(:not_found) |> json(%{error: "Document not found"})
    end
  end

  def delete(conn, %{"id" => doc_id}) do
    case RelationalStore.delete(:documents, doc_id) do
      :ok ->
        json(conn, %{success: true, message: "Document deleted"})
      {:error, reason} ->
        conn |> put_status(:bad_request) |> json(%{error: inspect(reason)})
    end
  end

  def search(conn, %{"query" => query}) do
    tenant_id = conn.assigns[:tenant_id]
    user_id = conn.assigns[:user_id]

    # RelationalStore.search always returns {:ok, list}, never {:error, ...}
    {:ok, results} = RelationalStore.search(:documents, query, %{
      tenant_id: tenant_id,
      user_id: user_id,
      limit: 20
    })

    json(conn, %{
      success: true,
      results: Enum.map(results, &format_document/1)
    })
  end

  defp format_document(doc) do
    %{
      id: doc.id,
      filename: doc.filename,
      content_type: doc.content_type,
      size_bytes: doc.file_size_bytes,
      content_hash: doc.content_hash,
      status: doc.status,
      uploaded_at: doc.inserted_at
    }
  end

  defp parse_metadata(nil), do: %{}
  defp parse_metadata(json) when is_binary(json) do
    case Jason.decode(json) do
      {:ok, map} -> map
      _ -> %{}
    end
  end
  defp parse_metadata(map) when is_map(map), do: map
end
