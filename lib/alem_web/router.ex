defmodule AlemWeb.Router do
  use AlemWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AlemWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :api_auth do
    plug :accepts, ["json"]
    plug AlemWeb.Plugs.AuthPlug
  end

  # ============================================================================
  # Public API Routes (No Auth Required)
  # ============================================================================

  scope "/api/auth", AlemWeb do
    pipe_through :api

    post "/signup", AuthController, :signup
    post "/login", AuthController, :login
  end

  # ============================================================================
  # Protected API Routes (Auth Required)
  # ============================================================================

  scope "/api", AlemWeb do
    pipe_through :api_auth

    # Auth
    get "/auth/me", AuthController, :me

    # Tenants
    get "/tenants", TenantController, :index
    post "/tenants/organizations", TenantController, :create_organization

    # File Upload (CAS)
    post "/upload", UploadController, :create

    # Namespace operations
    get "/documents", UploadController, :list
    get "/documents/:id", UploadController, :show
    delete "/documents/:id", UploadController, :delete
    post "/search", UploadController, :search
  end

  # ============================================================================
  # Test Endpoint (Public - for development)
  # ============================================================================

  scope "/api", AlemWeb do
    pipe_through :api

    get "/test-namespace", NamespaceController, :test
  end

  # ============================================================================
  # Dev Routes
  # ============================================================================

  if Application.compile_env(:alem, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: AlemWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
