defmodule Alem.Negotiation.Communication do
  @moduledoc """
  Negotiation communication schema - messages exchanged during negotiation.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "negotiation"

  @directions ~w(outbound inbound)
  @message_types ~w(opening counter_offer clarification final_offer acceptance rejection)
  @channels ~w(email portal phone)

  schema "negotiation_communications" do
    field :direction, :string
    field :message_type, :string
    field :channel, :string
    field :content, :string
    field :ai_drafted, :boolean, default: false
    field :ai_draft_original, :string
    field :human_edits, :map, default: %{}
    field :sent_at, :utc_datetime_usec

    belongs_to :negotiation, Alem.Negotiation.Negotiation, references: :id, type: :binary_id
    belongs_to :round, Alem.Negotiation.Round, references: :id, type: :binary_id
    belongs_to :sent_by, Alem.Core.User, references: :id, type: :binary_id

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:negotiation_id, :direction, :content]
  @optional_fields [
    :round_id, :message_type, :channel, :ai_drafted, :ai_draft_original,
    :human_edits, :sent_by_id, :sent_at
  ]

  def changeset(communication, attrs) do
    communication
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:direction, @directions)
    |> validate_inclusion(:message_type, [nil | @message_types])
    |> validate_inclusion(:channel, [nil | @channels])
    |> foreign_key_constraint(:negotiation_id)
  end
end
