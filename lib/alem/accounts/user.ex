defmodule Alem.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "users" do
    field :email, :string
    field :password, :string, virtual: true
    field :password_hash, :string
    field :full_name, :string
    field :role, :string
    field :status, :string

    belongs_to :tenant, Alem.Accounts.Tenant

    timestamps(type: :utc_datetime)
  end

  def changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :password, :full_name, :role, :status, :tenant_id])
    |> validate_required([:email, :tenant_id])
    |> validate_format(:email, ~r/@/)
    |> unique_constraint(:email)
    |> validate_inclusion(:role, ["owner", "admin", "member"])
    |> validate_inclusion(:status, ["active", "suspended"])
    |> hash_password()
  end

  defp hash_password(changeset) do
    case get_change(changeset, :password) do
      nil -> changeset
      password ->
        put_change(changeset, :password_hash, Pbkdf2.hash_pwd_salt(password))
    end
  end

  def verify_password(user, password) do
    Pbkdf2.verify_pass(password, user.password_hash)
  end
end
