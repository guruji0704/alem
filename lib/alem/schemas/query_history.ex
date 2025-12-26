defmodule Alem.Schemas.QueryHistory do
  @moduledoc """
  Schema for query history and analytics.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @timestamps_opts [type: :utc_datetime]

  schema "query_history" do
    field :namespace, :string
    field :query_text, :string
    field :response_text, :string
    field :chunks_retrieved, :integer
    field :confidence, :float
    field :latency_ms, :integer
    field :model, :string
    field :metadata, :map, default: %{}

    timestamps()
  end

  def changeset(query, attrs) do
    query
    |> cast(attrs, [:namespace, :query_text, :response_text, :chunks_retrieved,
                    :confidence, :latency_ms, :model, :metadata])
    |> validate_required([:namespace, :query_text])
  end
end
