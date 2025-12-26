defmodule Alem.Core.Vendor do
  @moduledoc """
  Vendor schema - vendor-specific data associated with an organization.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "core"

  @vendor_types ~w(cloud_provider reseller msp systems_integrator consultant software_vendor hardware_vendor distributor)
  @trust_tiers ~w(platinum gold silver bronze unverified)

  schema "vendors" do
    field :vendor_types, {:array, :string}, default: []
    field :status, :string, default: "pending"
    field :trust_tier, :string, default: "unverified"
    field :trust_score, :decimal, default: Decimal.new("0.0")
    field :capabilities, :map, default: %{}
    field :cloud_partnerships, :map, default: %{}
    field :certifications, :map, default: %{}
    field :performance_metrics, :map, default: %{}
    field :search_vector, Alem.Ecto.Types.TSVector

    belongs_to :organization, Alem.Core.Organization
    has_many :contacts, Alem.Core.VendorContact
    has_many :catalogs, Alem.Catalog.VendorCatalog
    has_many :responses, Alem.Procurement.Response
    has_many :negotiations, Alem.Negotiation.Negotiation
    has_one :onboarding, Alem.Onboarding.VendorOnboarding

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:organization_id]
  @optional_fields [:vendor_types, :status, :trust_tier, :trust_score, :capabilities, :cloud_partnerships, :certifications, :performance_metrics]

  def changeset(vendor, attrs) do
    vendor
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_vendor_types()
    |> validate_inclusion(:status, ["pending", "active", "inactive", "suspended"])
    |> validate_inclusion(:trust_tier, @trust_tiers)
    |> validate_number(:trust_score, greater_than_or_equal_to: 0, less_than_or_equal_to: 1)
    |> foreign_key_constraint(:organization_id)
    |> unique_constraint(:organization_id)
  end

  defp validate_vendor_types(changeset) do
    case get_field(changeset, :vendor_types) do
      nil -> changeset
      types ->
        invalid = Enum.reject(types, &(&1 in @vendor_types))
        if Enum.empty?(invalid) do
          changeset
        else
          add_error(changeset, :vendor_types, "contains invalid types: #{Enum.join(invalid, ", ")}")
        end
    end
  end

  @doc """
  Calculate and update trust tier based on trust score.
  """
  def calculate_trust_tier(trust_score) when is_number(trust_score) do
    cond do
      trust_score >= 0.9 -> "platinum"
      trust_score >= 0.75 -> "gold"
      trust_score >= 0.6 -> "silver"
      trust_score >= 0.4 -> "bronze"
      true -> "unverified"
    end
  end

  def calculate_trust_tier(%Decimal{} = score) do
    calculate_trust_tier(Decimal.to_float(score))
  end

  @doc """
  Get vendor type options.
  """
  def vendor_type_options do
    @vendor_types
    |> Enum.map(&{String.replace(&1, "_", " ") |> String.capitalize(), &1})
  end
end
