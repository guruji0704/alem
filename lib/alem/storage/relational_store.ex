defmodule Alem.Storage.RelationalStore do
  @moduledoc """
  Relational Storage Interface (PostgreSQL via Ecto)

  Handles structured data with full-text search.
  """

  require Logger
  import Ecto.Query

  alias Alem.Repo

  @doc """
  Insert a record.
  """
  def insert(table, attrs) do
    Logger.debug("[RelationalStore] INSERT INTO #{table}")

    # In production, use Ecto
    # schema_module(table).changeset(attrs) |> Repo.insert()

    {:ok, Map.put(attrs, :id, "generated-id")}
  end

  @doc """
  Get a record by ID.
  """
  def get(table, id) do
    Logger.debug("[RelationalStore] SELECT FROM #{table} WHERE id = #{id}")

    # schema_module(table) |> Repo.get(id)
    {:ok, nil}
  end

  @doc """
  Update a record.
  """
  def update(table, id, attrs) do
    Logger.debug("[RelationalStore] UPDATE #{table} WHERE id = #{id}")

    :ok
  end

  @doc """
  Delete a record.
  """
  def delete(table, id) do
    Logger.debug("[RelationalStore] DELETE FROM #{table} WHERE id = #{id}")

    :ok
  end

  @doc """
  Full-text search.
  """
  def search(table, query, filters \\ %{}) do
    Logger.debug("[RelationalStore] SEARCH #{table} FOR '#{query}'")

    # Use PostgreSQL full-text search
    # from(d in schema_module(table),
    #   where: fragment("to_tsvector('english', ?) @@ plainto_tsquery('english', ?)", d.text_content, ^query),
    #   where: d.user_id == ^filters.user_id,
    #   limit: ^Map.get(filters, :limit, 20)
    # ) |> Repo.all()

    []
  end

  @doc """
  Query with filters.
  """
  def query(table, filters) do
    Logger.debug("[RelationalStore] QUERY #{table}")

    []
  end
end
