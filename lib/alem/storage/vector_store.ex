defmodule Alem.Storage.VectorStore do
  @moduledoc """
  Vector Storage Interface (pgvector)

  Handles embedding storage and semantic search.

  ## Table Schema

  ```sql
  CREATE TABLE vectors (
    id TEXT PRIMARY KEY,
    namespace TEXT NOT NULL,
    document_id TEXT NOT NULL,
    chunk_id TEXT NOT NULL,
    embedding vector(1536),
    text TEXT,
    metadata JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW()
  );

  CREATE INDEX vectors_namespace_idx ON vectors(namespace);
  CREATE INDEX vectors_document_idx ON vectors(document_id);
  CREATE INDEX vectors_embedding_idx ON vectors USING ivfflat (embedding vector_cosine_ops);
  ```
  """

  require Logger
  import Ecto.Query

  alias Alem.Repo

  @doc """
  Upsert a vector record.
  """
  def upsert(namespace, chunk) do
    Logger.debug("[VectorStore] UPSERT #{namespace}/#{chunk.chunk_id}")

    # In production:
    # Repo.insert(
    #   %Alem.Schemas.Vector{
    #     id: chunk.chunk_id,
    #     namespace: namespace,
    #     document_id: chunk.document_id,
    #     chunk_id: chunk.chunk_id,
    #     embedding: chunk.embedding,
    #     text: chunk.text,
    #     metadata: chunk.metadata
    #   },
    #   on_conflict: :replace_all,
    #   conflict_target: :id
    # )

    :ok
  end

  @doc """
  Search for similar vectors.
  """
  def search(namespace, query_embedding, opts \\ %{}) do
    limit = Map.get(opts, :limit, 10)
    threshold = Map.get(opts, :threshold, 0.7)

    Logger.debug("[VectorStore] SEARCH #{namespace} limit=#{limit}")

    # In production, use pgvector:
    # from(v in Alem.Schemas.Vector,
    #   where: v.namespace == ^namespace,
    #   order_by: fragment("embedding <=> ?", ^query_embedding),
    #   limit: ^limit,
    #   select: %{
    #     chunk_id: v.chunk_id,
    #     document_id: v.document_id,
    #     text: v.text,
    #     score: fragment("1 - (embedding <=> ?)", ^query_embedding),
    #     metadata: v.metadata
    #   }
    # )
    # |> Repo.all()
    # |> Enum.filter(fn r -> r.score >= threshold end)

    {:ok, []}
  end

  @doc """
  Search with embedding (query is already a vector).
  """
  def search_by_embedding(namespace, embedding, opts \\ %{}) do
    search(namespace, embedding, opts)
  end

  @doc """
  Delete vectors for a document.
  """
  def delete_by_document(namespace, document_id) do
    Logger.debug("[VectorStore] DELETE #{namespace}/#{document_id}")

    # from(v in Alem.Schemas.Vector,
    #   where: v.namespace == ^namespace and v.document_id == ^document_id
    # ) |> Repo.delete_all()

    :ok
  end

  @doc """
  Delete all vectors for a namespace.
  """
  def delete_namespace(namespace) do
    Logger.debug("[VectorStore] DELETE NAMESPACE #{namespace}")

    # from(v in Alem.Schemas.Vector,
    #   where: v.namespace == ^namespace
    # ) |> Repo.delete_all()

    :ok
  end

  @doc """
  Get statistics for a namespace.
  """
  def stats(namespace) do
    Logger.debug("[VectorStore] STATS #{namespace}")

    # from(v in Alem.Schemas.Vector,
    #   where: v.namespace == ^namespace,
    #   select: %{
    #     count: count(v.id),
    #     documents: count(v.document_id, :distinct)
    #   }
    # ) |> Repo.one()

    {:ok, %{count: 0, documents: 0}}
  end
end
