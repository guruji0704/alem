defmodule Alem.Schemas.Entity do
  @moduledoc """
  Schema for knowledge graph entities.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, autogenerate: false}
  @timestamps_opts [type: :utc_datetime]

  schema "entities" do
    field :namespace, :string
    field :name, :string
    field :type, :string
    field :description, :string
    field :source_document_id, :string
    field :metadata, :map, default: %{}
    field :mention_count, :integer, default: 1

    has_many :outgoing_relationships, Alem.Schemas.Relationship, foreign_key: :source_entity_id
    has_many :incoming_relationships, Alem.Schemas.Relationship, foreign_key: :target_entity_id

    timestamps()
  end

  @entity_types ~w(person organization project document concept location event product)

  def changeset(entity, attrs) do
    entity
    |> cast(attrs, [:id, :namespace, :name, :type, :description,
                    :source_document_id, :metadata, :mention_count])
    |> validate_required([:id, :namespace, :name, :type])
    |> validate_inclusion(:type, @entity_types)
    |> unique_constraint([:namespace, :name, :type])
  end
end
