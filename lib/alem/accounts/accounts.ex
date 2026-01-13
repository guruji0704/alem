defmodule Alem.Accounts do
  @moduledoc """
  Context for managing users, tenants, and authentication.

  Handles both individual and organization tenants with full multi-user support.
  """

  import Ecto.Query
  alias Alem.Repo
  alias Alem.Accounts.{User, Tenant}

  # ============================================================================
  # Tenant Management
  # ============================================================================

  @doc """
  Create a new tenant (individual or organization).

  For individuals, also creates the owner user automatically.
  For organizations, you must add users separately.

  ## Examples

      # Individual
      iex> create_tenant(%{
        name: "Alice Personal",
        type: "individual",
        owner_email: "alice@example.com",
        owner_password: "password123",
        owner_name: "Alice Johnson"
      })
      {:ok, {%Tenant{}, %User{}}}

      # Organization
      iex> create_tenant(%{
        name: "Acme Corp",
        type: "organization"
      })
      {:ok, %Tenant{}}
  """
  def create_tenant(attrs) do
    Repo.transaction(fn ->
      # Generate unique tenant ID
      tenant_id = Ecto.UUID.generate()

      # Merge tenant ID into attributes
      tenant_attrs = Map.put(attrs, :id, tenant_id)

      # Create tenant
      tenant_changeset = Tenant.changeset(%Tenant{}, tenant_attrs)

      case Repo.insert(tenant_changeset) do
        {:ok, tenant} ->
          # If creating individual tenant, automatically create owner user
          if tenant.type == "individual" && attrs[:owner_email] do
            user_attrs = %{
              id: Ecto.UUID.generate(),
              tenant_id: tenant.id,
              email: attrs[:owner_email],
              password: attrs[:owner_password],
              full_name: attrs[:owner_name] || attrs[:name],
              role: "owner",
              status: "active"
            }

            case create_user(user_attrs) do
              {:ok, user} ->
                # Return both tenant and user for individual accounts
                {tenant, user}
              {:error, changeset} ->
                Repo.rollback(changeset)
            end
          else
            # For organizations, just return the tenant
            tenant
          end

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  @doc """
  Get tenant by ID.

  ## Examples

      iex> get_tenant("550e8400-e29b-41d4-a716-446655440000")
      %Tenant{id: "550e8400-...", name: "Alice Personal", type: "individual"}

      iex> get_tenant("nonexistent")
      nil
  """
  def get_tenant(id) do
    Repo.get(Tenant, id)
  end

  @doc """
  Get tenant by ID with users preloaded.

  ## Examples

      iex> get_tenant_with_users("7c9e6679-7425-40de-944b-e07fc1f90ae7")
      %Tenant{
        id: "7c9e6679-...",
        name: "Acme Corp",
        type: "organization",
        users: [%User{}, %User{}, ...]
      }
  """
  def get_tenant_with_users(id) do
    Repo.get(Tenant, id)
    |> Repo.preload(:users)
  end

  @doc """
  List all tenants with optional filters.

  ## Examples

      iex> list_tenants()
      [%Tenant{}, %Tenant{}, ...]

      iex> list_tenants(type: "organization")
      [%Tenant{type: "organization"}, ...]
  """
  def list_tenants(filters \\ []) do
    query = from t in Tenant, order_by: [desc: t.inserted_at]

    query = if type = filters[:type] do
      where(query, [t], t.type == ^type)
    else
      query
    end

    query = if status = filters[:status] do
      where(query, [t], t.status == ^status)
    else
      query
    end

    Repo.all(query)
  end

  @doc """
  Update tenant information.

  ## Examples

      iex> update_tenant(tenant, %{name: "New Name"})
      {:ok, %Tenant{}}
  """
  def update_tenant(%Tenant{} = tenant, attrs) do
    tenant
    |> Tenant.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Update tenant storage usage (increment or decrement).

  ## Examples

      iex> update_tenant_storage("550e8400-...", 1024000)  # Add 1MB
      {1, nil}

      iex> update_tenant_storage("550e8400-...", -512000)  # Remove 512KB
      {1, nil}
  """
  def update_tenant_storage(tenant_id, bytes_delta) do
    from(t in Tenant, where: t.id == ^tenant_id)
    |> Repo.update_all(inc: [storage_used_bytes: bytes_delta])
  end

  @doc """
  Delete a tenant (soft delete by changing status).

  ## Examples

      iex> delete_tenant(tenant)
      {:ok, %Tenant{status: "deleted"}}
  """
  def delete_tenant(%Tenant{} = tenant) do
    update_tenant(tenant, %{status: "deleted"})
  end

  # ============================================================================
  # User Management
  # ============================================================================

  @doc """
  Create a new user within a tenant.

  ## Examples

      iex> create_user(%{
        tenant_id: "7c9e6679-...",
        email: "charlie@acme.com",
        password: "password123",
        full_name: "Charlie Admin",
        role: "owner"
      })
      {:ok, %User{}}
  """
  def create_user(attrs) do
    # Auto-generate user ID if not provided
    attrs = if Map.has_key?(attrs, :id) do
      attrs
    else
      Map.put(attrs, :id, Ecto.UUID.generate())
    end

    %User{}
    |> User.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get user by ID with tenant preloaded.

  ## Examples

      iex> get_user("user-abc123")
      %User{
        id: "user-abc123",
        email: "alice@example.com",
        tenant: %Tenant{...}
      }
  """
  def get_user(id) do
    Repo.get(User, id)
    |> Repo.preload(:tenant)
  end

  @doc """
  Get user by email with tenant preloaded.

  ## Examples

      iex> get_user_by_email("alice@example.com")
      %User{email: "alice@example.com", tenant: %Tenant{...}}
  """
  def get_user_by_email(email) do
    Repo.get_by(User, email: email)
    |> Repo.preload(:tenant)
  end

  @doc """
  Update user information.

  ## Examples

      iex> update_user(user, %{full_name: "Alice Smith"})
      {:ok, %User{}}
  """
  def update_user(%User{} = user, attrs) do
    user
    |> User.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Update user role within a tenant.

  ## Examples

      iex> update_user_role("user-123", "admin")
      {:ok, %User{role: "admin"}}
  """
  def update_user_role(user_id, new_role) do
    user = Repo.get!(User, user_id)
    update_user(user, %{role: new_role})
  end

  @doc """
  Authenticate user with email and password.

  ## Examples

      iex> authenticate_user("alice@example.com", "password123")
      {:ok, %User{}}

      iex> authenticate_user("alice@example.com", "wrong")
      {:error, :invalid_credentials}
  """
  def authenticate_user(email, password) do
    case get_user_by_email(email) do
      nil ->
        # Run dummy check to prevent timing attacks
        Pbkdf2.no_user_verify()
        {:error, :invalid_credentials}

      user ->
        if user.status != "active" do
          {:error, :account_suspended}
        else
          if User.verify_password(user, password) do
            {:ok, user}
          else
            {:error, :invalid_credentials}
          end
        end
    end
  end

  @doc """
  List users in a tenant.

  ## Examples

      iex> list_users_in_tenant("7c9e6679-...")
      [%User{}, %User{}, %User{}]
  """
  def list_users_in_tenant(tenant_id) do
    from(u in User,
      where: u.tenant_id == ^tenant_id,
      order_by: [desc: u.inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  List users in a tenant with specific role.

  ## Examples

      iex> list_users_by_role("7c9e6679-...", "admin")
      [%User{role: "admin"}, %User{role: "admin"}]
  """
  def list_users_by_role(tenant_id, role) do
    from(u in User,
      where: u.tenant_id == ^tenant_id and u.role == ^role,
      order_by: [desc: u.inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Count users in a tenant.

  ## Examples

      iex> count_users_in_tenant("7c9e6679-...")
      3
  """
  def count_users_in_tenant(tenant_id) do
    from(u in User, where: u.tenant_id == ^tenant_id, select: count(u.id))
    |> Repo.one()
  end

  @doc """
  Delete a user (soft delete by changing status).

  ## Examples

      iex> delete_user(user)
      {:ok, %User{status: "suspended"}}
  """
  def delete_user(%User{} = user) do
    update_user(user, %{status: "suspended"})
  end

  @doc """
  Permanently delete a user from database.
  Use with caution!

  ## Examples

      iex> hard_delete_user(user)
      {:ok, %User{}}
  """
  def hard_delete_user(%User{} = user) do
    Repo.delete(user)
  end

  # ============================================================================
  # JWT Token Management
  # ============================================================================

  @doc """
  Generate JWT token for authenticated user.

  Token contains:
  - user_id
  - tenant_id
  - tenant_type (individual/organization)
  - email
  - role
  - expiration (7 days)

  ## Examples

      iex> generate_token(user)
      {:ok, "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."}
  """
  def generate_token(user) do
    # Ensure tenant is loaded
    user = if Ecto.assoc_loaded?(user.tenant) do
      user
    else
      Repo.preload(user, :tenant)
    end

    # Create claims
    claims = %{
      "user_id" => user.id,
      "tenant_id" => user.tenant_id,
      "tenant_type" => user.tenant.type,
      "email" => user.email,
      "role" => user.role,
      "exp" => DateTime.utc_now() |> DateTime.add(7, :day) |> DateTime.to_unix()
    }

    # Sign token
    signer = Joken.Signer.create("HS256", get_jwt_secret())

    case Joken.generate_and_sign(%{}, claims, signer) do
      {:ok, token, _claims} -> {:ok, token}
      error -> error
    end
  end

  @doc """
  Verify and decode JWT token.

  ## Examples

      iex> verify_token("valid_token")
      {:ok, %{"user_id" => "...", "tenant_id" => "...", ...}}

      iex> verify_token("invalid_token")
      {:error, :invalid_token}
  """
  def verify_token(token) do
    signer = Joken.Signer.create("HS256", get_jwt_secret())

    case Joken.verify_and_validate(%{}, token, signer) do
      {:ok, claims} -> {:ok, claims}
      {:error, _} -> {:error, :invalid_token}
    end
  end

  @doc """
  Refresh JWT token (generate new token with updated expiration).

  ## Examples

      iex> refresh_token("old_token")
      {:ok, "new_token"}
  """
  def refresh_token(old_token) do
    case verify_token(old_token) do
      {:ok, claims} ->
        user = get_user(claims["user_id"])
        generate_token(user)

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ============================================================================
  # Permission Checks
  # ============================================================================

  @doc """
  Check if user has specific role in their tenant.

  ## Examples

      iex> has_role?(user, "owner")
      true

      iex> has_role?(user, "admin")
      false
  """
  def has_role?(%User{role: role}, required_role) when is_binary(required_role) do
    role == required_role
  end

  def has_role?(%User{role: role}, required_roles) when is_list(required_roles) do
    role in required_roles
  end

  @doc """
  Check if user is owner of their tenant.

  ## Examples

      iex> is_owner?(user)
      true
  """
  def is_owner?(%User{role: "owner"}), do: true
  def is_owner?(_), do: false

  @doc """
  Check if user is admin or owner.

  ## Examples

      iex> is_admin_or_owner?(user)
      true
  """
  def is_admin_or_owner?(%User{role: role}) when role in ["owner", "admin"], do: true
  def is_admin_or_owner?(_), do: false

  @doc """
  Check if user belongs to a specific tenant.

  ## Examples

      iex> belongs_to_tenant?(user, "7c9e6679-...")
      true
  """
  def belongs_to_tenant?(%User{tenant_id: user_tenant_id}, tenant_id) do
    user_tenant_id == tenant_id
  end

  # ============================================================================
  # Search & Queries
  # ============================================================================

  @doc """
  Search users by email pattern.

  ## Examples

      iex> search_users_by_email("alice")
      [%User{email: "alice@example.com"}, ...]
  """
  def search_users_by_email(email_pattern) do
    pattern = "%#{email_pattern}%"

    from(u in User,
      where: ilike(u.email, ^pattern),
      order_by: [asc: u.email]
    )
    |> Repo.all()
  end

  @doc """
  Get tenant statistics.

  ## Examples

      iex> get_tenant_stats("7c9e6679-...")
      %{
        user_count: 3,
        storage_used_mb: 250.5,
        storage_limit_gb: 100,
        storage_percentage: 0.25
      }
  """
  def get_tenant_stats(tenant_id) do
    tenant = get_tenant(tenant_id)
    user_count = count_users_in_tenant(tenant_id)

    storage_used_mb = Float.round(tenant.storage_used_bytes / 1_024_000, 2)
    storage_limit_mb = tenant.storage_limit_gb * 1024
    storage_percentage = if storage_limit_mb > 0 do
      Float.round(storage_used_mb / storage_limit_mb, 4)
    else
      0.0
    end

    %{
      user_count: user_count,
      storage_used_mb: storage_used_mb,
      storage_limit_gb: tenant.storage_limit_gb,
      storage_percentage: storage_percentage,
      type: tenant.type,
      status: tenant.status
    }
  end

  # ============================================================================
  # Private Helpers
  # ============================================================================

  defp get_jwt_secret do
    Application.get_env(:joken, :default_signer) ||
      raise "JWT secret not configured in config/config.exs"
  end
end
