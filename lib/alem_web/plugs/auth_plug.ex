defmodule AlemWeb.Plugs.AuthPlug do
  @moduledoc """
  Plug to authenticate requests using JWT tokens.
  Extracts user_id and tenant_id from token.
  """

  import Plug.Conn
  import Phoenix.Controller
  alias Alem.Accounts

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] ->
        verify_token(conn, token)

      _ ->
        unauthorized(conn)
    end
  end

  defp verify_token(conn, token) do
    case Accounts.verify_token(token) do
      {:ok, claims} ->
        conn
        |> assign(:user_id, claims["user_id"])
        |> assign(:tenant_id, claims["tenant_id"])
        |> assign(:user_email, claims["email"])
        |> assign(:user_role, claims["role"])

      {:error, _reason} ->
        unauthorized(conn)
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "Unauthorized", message: "Invalid or missing token"})
    |> halt()
  end
end
