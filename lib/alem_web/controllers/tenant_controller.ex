defmodule AlemWeb.TenantController do
  use AlemWeb, :controller
  alias Alem.Accounts

  @doc """
  Create organization tenant (requires auth).

  POST /api/tenants/organizations
  Body: {
    "name": "Acme Corp",
    "settings": {...}
  }
  """
  def create_organization(conn, params) do
    _user_id = conn.assigns[:user_id]

    tenant_attrs = %{
      name: params["name"],
      type: "organization",
      status: "active",
      settings: params["settings"] || %{},
      storage_limit_gb: params["storage_limit_gb"] || 100
    }

    case Accounts.create_tenant(tenant_attrs) do
      {:ok, tenant} ->
        # Add creator as owner
        Accounts.create_user(%{
          tenant_id: tenant.id,
          email: conn.assigns[:user_email],
          role: "owner",
          status: "active"
        })

        json(conn, %{
          success: true,
          tenant: %{
            id: tenant.id,
            name: tenant.name,
            type: tenant.type,
            storage_limit_gb: tenant.storage_limit_gb
          }
        })

      {:error, changeset} ->
        conn
        |> put_status(:bad_request)
        |> json(%{success: false, errors: format_errors(changeset)})
    end
  end

  @doc """
  List user's tenants.

  GET /api/tenants
  """
  def index(conn, _params) do
    user_id = conn.assigns[:user_id]
    user = Accounts.get_user(user_id)

    json(conn, %{
      success: true,
      tenants: [
        %{
          id: user.tenant.id,
          name: user.tenant.name,
          type: user.tenant.type,
          role: user.role,
          storage_used_mb: Float.round(user.tenant.storage_used_bytes / 1_024_000, 2),
          storage_limit_gb: user.tenant.storage_limit_gb
        }
      ]
    })
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
