defmodule Alem.Core.User do
  @moduledoc """
  User schema and changesets.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @schema_prefix "core"

  schema "users" do
    field :email, :string
    field :password_hash, :string
    field :password, :string, virtual: true
    field :first_name, :string
    field :last_name, :string
    field :display_name, :string
    field :phone, :string
    field :avatar_url, :string
    field :status, :string, default: "pending"
    field :email_verified_at, :utc_datetime_usec
    field :preferences, :map, default: %{}
    field :search_vector, Alem.Ecto.Types.TSVector

    has_many :memberships, Alem.Core.OrganizationMembership
    has_many :organizations, through: [:memberships, :organization]
    has_many :credentials, Alem.Core.UserCredential
    has_many :mfa_methods, Alem.Core.UserMFA
    has_many :sessions, Alem.Core.Session
    has_many :roles, Alem.Core.UserRole

    timestamps(type: :utc_datetime_usec)
  end

  @required_fields [:email]
  @optional_fields [:first_name, :last_name, :display_name, :phone, :avatar_url, :status, :preferences]

  @doc """
  Changeset for user registration.
  """
  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, @required_fields ++ @optional_fields ++ [:password])
    |> validate_required(@required_fields ++ [:password])
    |> validate_email()
    |> validate_password()
    |> hash_password()
    |> generate_display_name()
  end

  @doc """
  Changeset for updating user profile.
  """
  def changeset(user, attrs) do
    user
    |> cast(attrs, @optional_fields)
    |> validate_email()
    |> generate_display_name()
  end

  @doc """
  Changeset for email changes.
  """
  def email_changeset(user, attrs) do
    user
    |> cast(attrs, [:email])
    |> validate_required([:email])
    |> validate_email()
    |> put_change(:email_verified_at, nil)
  end

  @doc """
  Changeset for password changes.
  """
  def password_changeset(user, attrs) do
    user
    |> cast(attrs, [:password])
    |> validate_required([:password])
    |> validate_password()
    |> hash_password()
  end

  defp validate_email(changeset) do
    changeset
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+$/, message: "must have the @ sign and no spaces")
    |> validate_length(:email, max: 160)
    |> update_change(:email, &String.downcase/1)
    |> unsafe_validate_unique(:email, Alem.Repo)
    |> unique_constraint(:email)
  end

  defp validate_password(changeset) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    |> validate_format(:password, ~r/[a-z]/, message: "must have at least one lowercase letter")
    |> validate_format(:password, ~r/[A-Z]/, message: "must have at least one uppercase letter")
    |> validate_format(:password, ~r/[0-9]/, message: "must have at least one digit")
    |> validate_format(:password, ~r/[!@#$%^&*(),.?":{}|<>]/, message: "must have at least one special character")
  end

  defp hash_password(changeset) do
    case get_change(changeset, :password) do
      nil -> changeset
      password -> put_change(changeset, :password_hash, Argon2.hash_pwd_salt(password))
    end
  end

  defp generate_display_name(changeset) do
    case {get_field(changeset, :display_name), get_field(changeset, :first_name), get_field(changeset, :last_name)} do
      {nil, first, last} when not is_nil(first) or not is_nil(last) ->
        display = [first, last] |> Enum.filter(& &1) |> Enum.join(" ")
        put_change(changeset, :display_name, display)
      _ ->
        changeset
    end
  end

  @doc """
  Verify password against hash.
  """
  def valid_password?(%__MODULE__{password_hash: hash}, password) when is_binary(hash) and byte_size(password) > 0 do
    Argon2.verify_pass(password, hash)
  end

  def valid_password?(_, _), do: false
end
