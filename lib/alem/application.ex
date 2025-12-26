defmodule Alem.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # Telemetry
      AlemWeb.Telemetry,

      # Database
      Alem.Repo,

      # PubSub for real-time features
      {Phoenix.PubSub, name: Alem.PubSub},

      # Presence tracking
      AlemWeb.Presence,

      # Cache (L1 ETS + L2 Redis)
      Alem.Cache,
      Alem.Cache.Redis,

      # Cache warmer
      Alem.Cache.Warmer,

      # Cache invalidation listener
      Alem.Cache.Invalidator,

      # DNS Cluster
      {DNSCluster, query: Application.get_env(:alem, :dns_cluster_query) || :ignore},

      # Start the Finch HTTP client for sending emails
      {Finch, name: Alem.Finch},

      # Background jobs
      {Oban, Application.fetch_env!(:alem, Oban)},

      # Start to serve requests, typically the last entry
      AlemWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Alem.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    AlemWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
