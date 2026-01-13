defmodule Alem.Repo.Migrations.CreateTenants do
  use Ecto.Migration

  def change do
    create table(:tenants, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :type, :string, null: false
      add :status, :string, default: "active"
      add :settings, :map, default: %{}
      add :storage_limit_gb, :integer, default: 10
      add :storage_used_bytes, :bigint, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:tenants, [:type])
    create index(:tenants, [:status])
  end
end
