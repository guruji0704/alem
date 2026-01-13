defmodule Alem.CAS.Deduplicator do
  @moduledoc """
  Handles deduplication logic for content-addressable storage.
  """

  import Ecto.Query
  alias Alem.Repo
  alias Alem.Schemas.Document

  @doc """
  Find existing document with same content hash in tenant.
  """
  def find_existing(tenant_id, content_hash) do
    query = from d in Document,
      where: d.tenant_id == ^tenant_id and d.content_hash == ^content_hash,
      where: d.status == "completed",
      limit: 1

    case Repo.one(query) do
      nil -> :not_found
      doc -> {:ok, doc}
    end
  end

  @doc """
  Increment reference count for shared content.
  """
  def increment_reference_count(content_hash) do
    from(d in Document,
      where: d.content_hash == ^content_hash and d.status == "completed"
    )
    |> Repo.update_all(inc: [reference_count: 1])
  end

  @doc """
  Decrement reference count when document is deleted.
  Returns :delete_physical if count reaches 0.
  """
  def decrement_reference_count(document_id) do
    doc = Repo.get!(Document, document_id)

    if doc.reference_count <= 1 do
      # Last reference - delete physical file
      {:ok, :delete_physical, doc}
    else
      # Other references exist - just decrement
      from(d in Document, where: d.id == ^document_id)
      |> Repo.update_all(inc: [reference_count: -1])

      {:ok, :keep_physical, doc}
    end
  end
end
