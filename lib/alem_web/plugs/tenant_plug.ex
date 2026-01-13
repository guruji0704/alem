defmodule AlemWeb.Plugs.TenantPlug do
  @moduledoc """
  Additional tenant verification plug.
  Ensures tenant exists and is active.
  """

  import Plug.Conn
  import Phoenix.Controller
  alias Alem.Accounts

  def init(opts), do: opts

  def call(conn, _opts) do
    tenant_id = conn.assigns[:tenant_id]

    case Accounts.get_tenant(tenant_id) do
      nil ->
        forbidden(conn, "Tenant not found")

      tenant ->
        if tenant.status == "active" do
          assign(conn, :tenant, tenant)
        else
          forbidden(conn, "Tenant account is suspended")
        end
    end
  end

  defp forbidden(conn, message) do
    conn
    |> put_status(:forbidden)
    |> json(%{error: "Forbidden", message: message})
    |> halt()
  end
end
