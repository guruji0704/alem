defmodule Alem.Accounts.Tenant do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "tenants" do
    field :name, :string
    field :type, :string  # "individual" or "organization"
    field :status, :string
    field :settings, :map
    field :storage_limit_gb, :integer
    field :storage_used_bytes, :integer

    has_many :users, Alem.Accounts.User
    has_many :documents, Alem.Schemas.Document

    timestamps(type: :utc_datetime)
  end

  def changeset(tenant, attrs) do
    tenant
    |> cast(attrs, [:name, :type, :status, :settings, :storage_limit_gb, :storage_used_bytes])
    |> validate_required([:name, :type])
    |> validate_inclusion(:type, ["individual", "organization"])
    |> validate_inclusion(:status, ["active", "suspended", "deleted"])
  end
end
