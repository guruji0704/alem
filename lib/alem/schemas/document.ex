defmodule Alem.Schemas.Document do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "documents" do
    field :filename, :string
    field :content_type, :string
    field :file_size_bytes, :integer

    # CAS fields
    field :content_hash, :string  # SHA-256
    field :storage_key, :string   # S3 path

    field :text_content, :string
    field :metadata, :map
    field :status, :string
    field :reference_count, :integer

    belongs_to :tenant, Alem.Accounts.Tenant
    belongs_to :user, Alem.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(document, attrs) do
    document
    |> cast(attrs, [
      :tenant_id, :user_id, :filename, :content_type, :file_size_bytes,
      :content_hash, :storage_key, :text_content, :metadata, :status, :reference_count
    ])
    |> validate_required([:tenant_id, :filename, :file_size_bytes, :content_hash, :storage_key])
  end
end
