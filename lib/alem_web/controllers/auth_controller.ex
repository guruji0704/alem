defmodule AlemWeb.AuthController do
  use AlemWeb, :controller
  alias Alem.Accounts

  @doc """
  Sign up - creates new individual tenant + owner user.

  POST /api/auth/signup
  Body: {
    "name": "John Doe",
    "email": "john@example.com",
    "password": "secure_password"
  }
  """
  def signup(conn, params) do
    tenant_attrs = %{
      name: params["name"] || "Personal Account",
      type: "individual",
      status: "active",
      storage_limit_gb: 10,
      owner_email: params["email"],
      owner_password: params["password"],
      owner_name: params["name"]
    }

    case Accounts.create_tenant(tenant_attrs) do
      {:ok, {tenant, user}} ->
        {:ok, token} = Accounts.generate_token(user)

        json(conn, %{
          success: true,
          message: "Account created successfully",
          token: token,
          user: %{
            id: user.id,
            email: user.email,
            full_name: user.full_name,
            role: user.role
          },
          tenant: %{
            id: tenant.id,
            name: tenant.name,
            type: tenant.type
          }
        })

      {:error, changeset} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          success: false,
          error: "Signup failed",
          errors: format_errors(changeset)
        })
    end
  end

  @doc """
  Login - authenticate user and return JWT token.

  POST /api/auth/login
  Body: {
    "email": "john@example.com",
    "password": "secure_password"
  }
  """
  def login(conn, %{"email" => email, "password" => password}) do
    case Accounts.authenticate_user(email, password) do
      {:ok, user} ->
        {:ok, token} = Accounts.generate_token(user)

        json(conn, %{
          success: true,
          token: token,
          user: %{
            id: user.id,
            email: user.email,
            full_name: user.full_name,
            role: user.role,
            tenant_id: user.tenant_id
          },
          tenant: %{
            id: user.tenant.id,
            name: user.tenant.name,
            type: user.tenant.type
          }
        })

      {:error, :invalid_credentials} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{
          success: false,
          error: "Invalid email or password"
        })

      {:error, :account_suspended} ->
        conn
        |> put_status(:forbidden)
        |> json(%{
          success: false,
          error: "Account is suspended"
        })
    end
  end

  @doc """
  Get current user info (requires auth).

  GET /api/auth/me
  Headers: Authorization: Bearer <token>
  """
  def me(conn, _params) do
    user_id = conn.assigns[:user_id]

    case Accounts.get_user(user_id) do
      nil ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "User not found"})

      user ->
        json(conn, %{
          success: true,
          user: %{
            id: user.id,
            email: user.email,
            full_name: user.full_name,
            role: user.role,
            status: user.status,
            tenant_id: user.tenant_id
          },
          tenant: %{
            id: user.tenant.id,
            name: user.tenant.name,
            type: user.tenant.type,
            storage_used_mb: Float.round(user.tenant.storage_used_bytes / 1_024_000, 2),
            storage_limit_gb: user.tenant.storage_limit_gb
          }
        })
    end
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
