defmodule Alem.Schemas.Relationship do
  @moduledoc """
  Schema for knowledge graph relationships.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, autogenerate: false}
  @timestamps_opts [type: :utc_datetime]

  schema "relationships" do
    field :namespace, :string
    field :type, :string
    field :description, :string
    field :source_document_id, :string
    field :metadata, :map, default: %{}
    field :weight, :float, default: 1.0

    belongs_to :source_entity, Alem.Schemas.Entity, type: :string
    belongs_to :target_entity, Alem.Schemas.Entity, type: :string

    timestamps()
  end

  @relationship_types ~w(works_for manages owns mentions related_to part_of created_by located_in employs)

  def changeset(relationship, attrs) do
    relationship
    |> cast(attrs, [:id, :namespace, :source_entity_id, :target_entity_id,
                    :type, :description, :source_document_id, :metadata, :weight])
    |> validate_required([:id, :namespace, :source_entity_id, :target_entity_id, :type])
    |> validate_inclusion(:type, @relationship_types)
    |> foreign_key_constraint(:source_entity_id)
    |> foreign_key_constraint(:target_entity_id)
  end
end
