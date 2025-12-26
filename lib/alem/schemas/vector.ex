defmodule Alem.Schemas.Vector do
  @moduledoc """
  Schema for vector embeddings stored in pgvector.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, autogenerate: false}
  @timestamps_opts [type: :utc_datetime]

  schema "vectors" do
    field :namespace, :string
    field :document_id, :string
    field :chunk_id, :string
    field :chunk_index, :integer
    field :embedding, Pgvector.Ecto.Vector
    field :text, :string
    field :start_char, :integer
    field :end_char, :integer
    field :metadata, :map, default: %{}

    timestamps()
  end

  def changeset(vector, attrs) do
    vector
    |> cast(attrs, [:id, :namespace, :document_id, :chunk_id, :chunk_index,
                    :embedding, :text, :start_char, :end_char, :metadata])
    |> validate_required([:id, :namespace, :document_id, :chunk_id])
  end
end
