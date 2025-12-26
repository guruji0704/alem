defmodule Alem.Core.Organization do
  @moduledoc """
  Organization schema - represents buyer and vendor organizations.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "core"

  schema "organizations" do
    field :name, :string
    field :legal_name, :string
    field :organization_type, :string  # buyer, vendor, both
    field :status, :string, default: "active"
    field :profile, :map, default: %{}
    field :settings, :map, default: %{}
    field :search_vector, Alem.Ecto.Types.TSVector

    has_many :memberships, Alem.Core.OrganizationMembership
    has_many :users, through: [:memberships, :user]
    has_one :vendor, Alem.Core.Vendor
    has_many :procurements, Alem.Procurement.Procurement
    has_many :documents, Alem.Documents.Document

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:name, :organization_type]
  @optional_fields [:legal_name, :status, :profile, :settings]

  def changeset(organization, attrs) do
    organization
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:organization_type, ["buyer", "vendor", "both"])
    |> validate_inclusion(:status, ["active", "inactive", "suspended"])
    |> validate_length(:name, min: 2, max: 255)
  end

  def create_changeset(organization, attrs) do
    organization
    |> changeset(attrs)
    |> put_default_settings()
  end

  defp put_default_settings(changeset) do
    default_settings = %{
      "notifications" => %{
        "email" => true,
        "in_app" => true
      },
      "procurement" => %{
        "default_currency" => "USD",
        "require_approval" => true,
        "approval_threshold" => 10000
      }
    }

    case get_field(changeset, :settings) do
      nil -> put_change(changeset, :settings, default_settings)
      %{} -> put_change(changeset, :settings, default_settings)
      settings -> put_change(changeset, :settings, Map.merge(default_settings, settings))
    end
  end
end
