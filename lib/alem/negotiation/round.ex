defmodule Alem.Negotiation.Round do
  @moduledoc """
  Negotiation round schema - individual rounds within a negotiation.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "negotiation"

  @momentum_values ~w(positive negative stalled)

  schema "negotiation_rounds" do
    field :round_number, :integer
    field :our_position, :map, default: %{}
    field :vendor_position, :map, default: %{}
    field :our_movement, :map, default: %{}
    field :vendor_movement, :map, default: %{}
    field :gap_value, :decimal
    field :gap_percent, :decimal
    field :tactics_employed, {:array, :string}, default: []
    field :momentum, :string
    field :notes, :string
    field :completed_at, :utc_datetime_usec

    belongs_to :negotiation, Alem.Negotiation.Negotiation, references: :id, type: :binary_id

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:negotiation_id, :round_number]
  @optional_fields [
    :our_position, :vendor_position, :our_movement, :vendor_movement,
    :gap_value, :gap_percent, :tactics_employed, :momentum, :notes, :completed_at
  ]

  def changeset(round, attrs) do
    round
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_number(:round_number, greater_than: 0)
    |> validate_inclusion(:momentum, [nil | @momentum_values])
    |> foreign_key_constraint(:negotiation_id)
    |> unique_constraint([:negotiation_id, :round_number])
  end

  def create_changeset(round, attrs, prev_round \\ nil) do
    round
    |> changeset(attrs)
    |> calculate_movement(prev_round)
    |> calculate_gap()
    |> calculate_momentum(prev_round)
  end

  defp calculate_movement(changeset, nil), do: changeset
  defp calculate_movement(changeset, prev_round) do
    our_current = get_field(changeset, :our_position)
    vendor_current = get_field(changeset, :vendor_position)

    our_prev = prev_round.our_position
    vendor_prev = prev_round.vendor_position

    our_movement = calculate_position_movement(our_prev, our_current)
    vendor_movement = calculate_position_movement(vendor_prev, vendor_current)

    changeset
    |> put_change(:our_movement, our_movement)
    |> put_change(:vendor_movement, vendor_movement)
  end

  defp calculate_position_movement(prev, current) do
    prev_total = get_in(prev, ["total"]) || 0
    current_total = get_in(current, ["total"]) || 0

    %{
      "amount" => current_total - prev_total,
      "percent" => if(prev_total > 0, do: (current_total - prev_total) / prev_total * 100, else: 0)
    }
  end

  defp calculate_gap(changeset) do
    our = get_field(changeset, :our_position)
    vendor = get_field(changeset, :vendor_position)

    our_total = get_in(our, ["total"]) || 0
    vendor_total = get_in(vendor, ["total"]) || 0

    gap_value = vendor_total - our_total
    gap_percent = if(vendor_total > 0, do: gap_value / vendor_total * 100, else: 0)

    changeset
    |> put_change(:gap_value, Decimal.from_float(gap_value))
    |> put_change(:gap_percent, Decimal.from_float(gap_percent))
  end

  defp calculate_momentum(changeset, nil), do: put_change(changeset, :momentum, "positive")
  defp calculate_momentum(changeset, prev_round) do
    current_gap = Decimal.to_float(get_field(changeset, :gap_value) || Decimal.new(0))
    prev_gap = Decimal.to_float(prev_round.gap_value || Decimal.new(0))

    momentum = cond do
      current_gap < prev_gap * 0.9 -> "positive"
      current_gap > prev_gap * 1.1 -> "negative"
      true -> "stalled"
    end

    put_change(changeset, :momentum, momentum)
  end
end
