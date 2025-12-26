defmodule AlemWeb.Router do
  use AlemWeb, :router

  import AlemWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AlemWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug AlemWeb.Plugs.RateLimit
  end

  pipeline :api_auth do
    plug AlemWeb.Plugs.APIAuth
  end

  pipeline :graphql do
    plug :accepts, ["json"]
    plug AlemWeb.Plugs.APIAuth
  end

  # ============================================================================
  # Public Routes
  # ============================================================================

  scope "/", AlemWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # ============================================================================
  # Authentication Routes
  # ============================================================================

  scope "/auth", AlemWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/login", AuthController, :login
    post "/login", AuthController, :create_session
    get "/register", AuthController, :register
    post "/register", AuthController, :create_user
    get "/forgot-password", AuthController, :forgot_password
    post "/forgot-password", AuthController, :send_reset_email
    get "/reset-password/:token", AuthController, :reset_password
    post "/reset-password/:token", AuthController, :update_password

    # OAuth
    get "/:provider", AuthController, :oauth_request
    get "/:provider/callback", AuthController, :oauth_callback
  end

  scope "/auth", AlemWeb do
    pipe_through [:browser]

    delete "/logout", AuthController, :logout
  end

  # ============================================================================
  # Authenticated App Routes
  # ============================================================================

  scope "/app", AlemWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :authenticated,
      on_mount: [{AlemWeb.UserAuth, :ensure_authenticated}] do

      # Dashboard
      live "/", DashboardLive, :index
      live "/dashboard", DashboardLive, :index

      # Procurements
      live "/procurements", Procurement.IndexLive, :index
      live "/procurements/new", Procurement.NewLive, :new
      live "/procurements/:id", Procurement.ShowLive, :show
      live "/procurements/:id/edit", Procurement.EditLive, :edit
      live "/procurements/:id/responses", Procurement.ResponsesLive, :index
      live "/procurements/:id/comparison", Procurement.ComparisonLive, :index

      # Negotiations
      live "/negotiations", Negotiation.IndexLive, :index
      live "/negotiations/:id", Negotiation.ShowLive, :show

      # Vendors
      live "/vendors", Vendor.IndexLive, :index
      live "/vendors/:id", Vendor.ShowLive, :show
      live "/vendors/invite", Vendor.InviteLive, :new

      # Catalog
      live "/catalog", Catalog.IndexLive, :index
      live "/catalog/:id", Catalog.ShowLive, :show

      # Reports
      live "/reports", Report.IndexLive, :index
      live "/reports/spend", Report.SpendLive, :index
      live "/reports/savings", Report.SavingsLive, :index

      # Settings
      live "/settings", Settings.IndexLive, :index
      live "/settings/organization", Settings.OrganizationLive, :index
      live "/settings/users", Settings.UsersLive, :index
      live "/settings/integrations", Settings.IntegrationsLive, :index
      live "/settings/security", Settings.SecurityLive, :index
    end
  end

  # ============================================================================
  # API Routes
  # ============================================================================

  scope "/api/v1", AlemWeb.API.V1 do
    pipe_through [:api, :api_auth]

    # Procurements
    resources "/procurements", ProcurementController, except: [:new, :edit]
    post "/procurements/:id/send", ProcurementController, :send_to_vendors
    get "/procurements/:id/comparison", ProcurementController, :comparison

    # Responses
    resources "/responses", ResponseController, only: [:index, :show, :update]
    post "/responses/:id/process", ResponseController, :process

    # Negotiations
    resources "/negotiations", NegotiationController, except: [:new, :edit]
    post "/negotiations/:id/rounds", NegotiationController, :create_round
    post "/negotiations/:id/draft", NegotiationController, :draft_message
    get "/negotiations/:id/analysis", NegotiationController, :analysis

    # Vendors
    resources "/vendors", VendorController, except: [:new, :edit]
    post "/vendors/:id/invite", VendorController, :invite
    get "/vendors/:id/catalog", VendorController, :catalog

    # Catalog
    resources "/catalog", CatalogController, only: [:index, :show]

    # Search
    get "/search", SearchController, :search
    get "/search/vendors", SearchController, :vendors
    get "/search/catalog", SearchController, :catalog
    get "/search/procurements", SearchController, :procurements
    get "/search/suggest", SearchController, :suggest
    post "/search/select", SearchController, :record_selection
    get "/search/recent", SearchController, :recent
    get "/search/popular", SearchController, :popular

    # Users
    get "/me", UserController, :me
    put "/me", UserController, :update
    get "/me/organizations", UserController, :organizations

    # Organizations
    resources "/organizations", OrganizationController, except: [:new, :edit]
    get "/organizations/:id/members", OrganizationController, :members
    post "/organizations/:id/members", OrganizationController, :add_member

    # Webhooks (inbound)
    post "/webhooks/email", WebhookController, :email
    post "/webhooks/vendor/:vendor_id/catalog", WebhookController, :catalog_update
  end

  # ============================================================================
  # GraphQL
  # ============================================================================

  scope "/graphql" do
    pipe_through :graphql

    forward "/", Absinthe.Plug,
      schema: AlemWeb.GraphQL.Schema,
      json_codec: Jason
  end

  if Mix.env() == :dev do
    forward "/graphiql", Absinthe.Plug.GraphiQL,
      schema: AlemWeb.GraphQL.Schema,
      interface: :playground
  end

  # ============================================================================
  # Admin & Development Routes
  # ============================================================================

  # Enable LiveDashboard in development
  if Application.compile_env(:alem, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: AlemWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
