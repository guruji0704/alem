defmodule Alem.Procurement.Procurement do
  @moduledoc """
  Procurement schema - RFQ, RFP, RFI records.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "procurement"

  @procurement_types ~w(rfq rfp rfi)
  @statuses ~w(draft pending_approval approved sourcing sent responses_received evaluation negotiation awarded closed cancelled)

  schema "procurements" do
    field :reference_number, :string
    field :title, :string
    field :description, :string
    field :procurement_type, :string
    field :status, :string, default: "draft"
    field :categories, {:array, :string}, default: []
    field :budget_min, :decimal
    field :budget_max, :decimal
    field :currency, :string, default: "USD"
    field :requirements, {:array, :map}, default: []
    field :evaluation_criteria, :map, default: %{}
    field :tco_parameters, :map, default: %{}
    field :compliance_requirements, {:array, :string}, default: []
    field :target_response_date, :date
    field :target_award_date, :date
    field :search_vector, Alem.Ecto.Types.TSVector

    belongs_to :organization, Alem.Core.Organization, references: :id, type: :binary_id
    belongs_to :owner, Alem.Core.User, references: :id, type: :binary_id
    has_many :solicitations, Alem.Procurement.Solicitation
    has_many :responses, Alem.Procurement.Response
    has_many :awards, Alem.Procurement.Award
    has_many :negotiations, Alem.Negotiation.Negotiation

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:organization_id, :title, :procurement_type]
  @optional_fields [
    :owner_id, :description, :status, :categories, :budget_min, :budget_max,
    :currency, :requirements, :evaluation_criteria, :tco_parameters,
    :compliance_requirements, :target_response_date, :target_award_date
  ]

  def changeset(procurement, attrs) do
    procurement
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:procurement_type, @procurement_types)
    |> validate_inclusion(:status, @statuses)
    |> validate_budget_range()
    |> validate_dates()
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:owner_id)
  end

  def create_changeset(procurement, attrs) do
    procurement
    |> changeset(attrs)
    |> put_change(:status, "draft")
  end

  def status_changeset(procurement, new_status) do
    procurement
    |> cast(%{status: new_status}, [:status])
    |> validate_status_transition(procurement.status)
  end

  defp validate_budget_range(changeset) do
    min = get_field(changeset, :budget_min)
    max = get_field(changeset, :budget_max)

    cond do
      is_nil(min) or is_nil(max) -> changeset
      Decimal.compare(min, max) == :gt ->
        add_error(changeset, :budget_max, "must be greater than or equal to minimum")
      true -> changeset
    end
  end

  defp validate_dates(changeset) do
    response_date = get_field(changeset, :target_response_date)
    award_date = get_field(changeset, :target_award_date)

    cond do
      is_nil(response_date) or is_nil(award_date) -> changeset
      Date.compare(response_date, award_date) == :gt ->
        add_error(changeset, :target_award_date, "must be after response deadline")
      true -> changeset
    end
  end

  defp validate_status_transition(changeset, current_status) do
    new_status = get_change(changeset, :status)

    valid_transitions = %{
      "draft" => ["pending_approval", "sourcing", "cancelled"],
      "pending_approval" => ["approved", "draft", "cancelled"],
      "approved" => ["sourcing", "cancelled"],
      "sourcing" => ["sent", "cancelled"],
      "sent" => ["responses_received", "cancelled"],
      "responses_received" => ["evaluation", "cancelled"],
      "evaluation" => ["negotiation", "awarded", "cancelled"],
      "negotiation" => ["awarded", "cancelled"],
      "awarded" => ["closed"],
      "closed" => [],
      "cancelled" => []
    }

    allowed = Map.get(valid_transitions, current_status, [])

    if new_status in allowed do
      changeset
    else
      add_error(changeset, :status, "invalid transition from #{current_status} to #{new_status}")
    end
  end

  @doc """
  Get valid status transitions from current status.
  """
  def valid_transitions(current_status) do
    %{
      "draft" => ["pending_approval", "sourcing", "cancelled"],
      "pending_approval" => ["approved", "draft", "cancelled"],
      "approved" => ["sourcing", "cancelled"],
      "sourcing" => ["sent", "cancelled"],
      "sent" => ["responses_received", "cancelled"],
      "responses_received" => ["evaluation", "cancelled"],
      "evaluation" => ["negotiation", "awarded", "cancelled"],
      "negotiation" => ["awarded", "cancelled"],
      "awarded" => ["closed"],
      "closed" => [],
      "cancelled" => []
    }
    |> Map.get(current_status, [])
  end
end
