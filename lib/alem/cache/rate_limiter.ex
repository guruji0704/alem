defmodule Alem.Cache.RateLimiter do
  @moduledoc """
  Rate limiting using Redis sorted sets with sliding window algorithm.
  """

  alias Alem.Cache.Redis

  @doc """
  Check and record a request against rate limit.
  Returns {:ok, remaining} or {:error, :rate_limited, retry_after_ms}
  """
  def check_rate_limit(key, window_ms, max_requests) do
    now = System.system_time(:millisecond)
    window_start = now - window_ms

    commands = [
      # Remove old entries
      ["ZREMRANGEBYSCORE", key, "-inf", window_start],
      # Count current entries
      ["ZCARD", key],
      # Add current request
      ["ZADD", key, now, "#{now}-#{:rand.uniform(1_000_000)}"],
      # Set expiration
      ["PEXPIRE", key, window_ms]
    ]

    case Redis.transaction(commands) do
      {:ok, [_removed, count, _added, _expire]} ->
        if count < max_requests do
          {:ok, max_requests - count - 1}
        else
          # Calculate retry after
          {:ok, oldest} = Redis.command(["ZRANGE", key, 0, 0, "WITHSCORES"])
          retry_after = calculate_retry_after(oldest, window_ms, now)
          {:error, :rate_limited, retry_after}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Check rate limit across multiple tiers (e.g., per minute, per hour, per day).
  """
  def check_tiered_rate_limit(base_key, tiers) do
    results = Enum.map(tiers, fn {name, window_ms, max_requests} ->
      key = "#{base_key}:#{name}"
      {name, check_rate_limit(key, window_ms, max_requests)}
    end)

    case Enum.find(results, fn {_, result} -> match?({:error, :rate_limited, _}, result) end) do
      nil ->
        remaining = results
        |> Enum.map(fn {name, {:ok, remaining}} -> {name, remaining} end)
        |> Map.new()
        {:ok, remaining}

      {tier, {:error, :rate_limited, retry_after}} ->
        {:error, :rate_limited, %{tier: tier, retry_after: retry_after}}
    end
  end

  @doc """
  Get current rate limit status without consuming a request.
  """
  def get_status(key, window_ms) do
    now = System.system_time(:millisecond)
    window_start = now - window_ms

    commands = [
      ["ZREMRANGEBYSCORE", key, "-inf", window_start],
      ["ZCARD", key]
    ]

    case Redis.pipeline(commands) do
      {:ok, [_removed, count]} ->
        {:ok, count}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Reset rate limit for a key.
  """
  def reset(key) do
    Redis.del(key)
  end

  # ============================================================================
  # Private Functions
  # ============================================================================

  defp calculate_retry_after([], window_ms, _now), do: window_ms

  defp calculate_retry_after([_member, score_str], window_ms, now) do
    oldest_timestamp = String.to_integer(score_str)
    expires_at = oldest_timestamp + window_ms
    max(0, expires_at - now)
  end
end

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

  def call(conn, opts) do
    if should_rate_limit?(conn, opts) do
      key = build_key(conn, opts.by)

      case RateLimiter.check_tiered_rate_limit(key, opts.limits) do
        {:ok, remaining} ->
          conn
          |> put_rate_limit_headers(remaining, opts.limits)

        {:error, :rate_limited, info} ->
          conn
          |> put_resp_header("retry-after", Integer.to_string(div(info.retry_after, 1000)))
          |> put_resp_header("x-ratelimit-limit", get_limit_for_tier(opts.limits, info.tier))
          |> put_resp_header("x-ratelimit-remaining", "0")
          |> put_resp_content_type("application/json")
          |> send_resp(429, Jason.encode!(%{
            error: "rate_limited",
            message: "Too many requests",
            retry_after: div(info.retry_after, 1000),
            tier: info.tier
          }))
          |> halt()
      end
    else
      conn
    end
  end

  defp should_rate_limit?(conn, opts) do
    action = conn.private[:phoenix_action]

    cond do
      opts.only && action not in opts.only -> false
      opts.except && action in opts.except -> false
      true -> true
    end
  end

  defp build_key(conn, :ip) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    "rate_limit:ip:#{ip}"
  end

  defp build_key(conn, :user) do
    case conn.assigns[:current_user] do
      nil -> build_key(conn, :ip)
      user -> "rate_limit:user:#{user.id}"
    end
  end

  defp build_key(conn, :api_key) do
    case get_req_header(conn, "x-api-key") do
      [key | _] -> "rate_limit:api_key:#{key}"
      [] -> build_key(conn, :ip)
    end
  end

  defp build_key(conn, func) when is_function(func, 1) do
    func.(conn)
  end

  defp put_rate_limit_headers(conn, remaining, limits) do
    {_, _, max} = Enum.find(limits, fn {name, _, _} -> name == :minute end) || {nil, nil, 60}

    conn
    |> put_resp_header("x-ratelimit-limit", Integer.to_string(max))
    |> put_resp_header("x-ratelimit-remaining", Integer.to_string(remaining[:minute] || 0))
  end

  defp get_limit_for_tier(limits, tier) do
    case Enum.find(limits, fn {name, _, _} -> name == tier end) do
      {_, _, max} -> Integer.to_string(max)
      nil -> "0"
    end
  end
end
