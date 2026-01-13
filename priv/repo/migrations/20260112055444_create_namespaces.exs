defmodule Alem.Repo.Migrations.CreateNamespaces do
  use Ecto.Migration

  def change do
    create table(:namespaces, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :tenant_id, references(:tenants, type: :binary_id, on_delete: :delete_all), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false

      add :config, :map, default: %{}
      add :status, :string, default: "active"
      add :document_count, :integer, default: 0
      add :storage_bytes, :bigint, default: 0
      add :last_activity_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:namespaces, [:tenant_id])
    create index(:namespaces, [:user_id])
    create unique_index(:namespaces, [:tenant_id, :user_id])
  end
end
