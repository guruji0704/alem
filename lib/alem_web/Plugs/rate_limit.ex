defmodule AlemWeb.Plugs.RateLimit do
  @moduledoc """
  Plug for rate limiting HTTP requests.
  """

  import Plug.Conn
  alias Alem.Cache.RateLimiter

  @default_limits [
    {:minute, :timer.minutes(1), 60},
    {:hour, :timer.hours(1), 1000},
    {:day, :timer.hours(24), 10000}
  ]

  def init(opts) do
    %{
      limits: opts[:limits] || @default_limits,
      by: opts[:by] || :ip,
      only: opts[:only],
      except: opts[:except]
    }
  end
end
