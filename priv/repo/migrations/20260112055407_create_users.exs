defmodule Alem.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :tenant_id, references(:tenants, type: :binary_id, on_delete: :delete_all), null: false
      add :email, :string, null: false
      add :password_hash, :string, null: false
      add :full_name, :string
      add :role, :string, default: "member"
      add :status, :string, default: "active"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:email])
    create index(:users, [:tenant_id])
    create index(:users, [:tenant_id, :role])
  end
end
