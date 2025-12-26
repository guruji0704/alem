defmodule Alem.Schemas.Document do
  @moduledoc """
  Schema for documents stored in PostgreSQL.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, autogenerate: false}
  @timestamps_opts [type: :utc_datetime]

  schema "documents" do
    field :user_id, :string
    field :filename, :string
    field :content_type, :string
    field :object_key, :string
    field :text_content, :string
    field :metadata, :map, default: %{}
    field :status, :string, default: "pending"
    field :chunk_count, :integer, default: 0
    field :byte_size, :integer, default: 0
    field :embedded_at, :utc_datetime

    timestamps()
  end

  def changeset(document, attrs) do
    document
    |> cast(attrs, [:id, :user_id, :filename, :content_type, :object_key,
                    :text_content, :metadata, :status, :chunk_count, :byte_size, :embedded_at])
    |> validate_required([:id, :user_id, :filename])
    |> validate_inclusion(:status, ["pending", "processing", "ready", "error"])
  end
end
