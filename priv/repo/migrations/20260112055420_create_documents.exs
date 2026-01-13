defmodule Alem.Repo.Migrations.CreateDocuments do
  use Ecto.Migration

  def change do
    create table(:documents, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :tenant_id, references(:tenants, type: :binary_id, on_delete: :delete_all), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)

      add :filename, :string, null: false
      add :content_type, :string
      add :file_size_bytes, :bigint, null: false

      add :content_hash, :string, null: false
      add :storage_key, :string, null: false

      add :text_content, :text
      add :metadata, :map, default: %{}
      add :status, :string, default: "processing"
      add :reference_count, :integer, default: 1

      timestamps(type: :utc_datetime)
    end

    create index(:documents, [:tenant_id])
    create index(:documents, [:user_id])
    create index(:documents, [:tenant_id, :user_id])
    create index(:documents, [:content_hash])
    create index(:documents, [:tenant_id, :content_hash])
    create index(:documents, [:filename])
    create index(:documents, [:status])

    execute(
      "CREATE INDEX documents_text_content_idx ON documents USING GIN (to_tsvector('english', text_content))",
      "DROP INDEX documents_text_content_idx"
    )
  end
end
