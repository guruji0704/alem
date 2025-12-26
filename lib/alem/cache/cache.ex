defmodule Alem.Cache do
  @moduledoc """
  Multi-level cache manager with L1 (ETS) and L2 (Redis) support.
  """

  use GenServer
  require Logger

  @l1_table :alem_cache_l1
  @l1_cleanup_interval :timer.minutes(1)

  # ============================================================================
  # Client API
  # ============================================================================

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Get a value from cache, checking L1 first, then L2.
  """
  def get(key) do
    case get_l1(key) do
      {:ok, value} ->
        {:ok, value}

      :miss ->
        case get_l2(key) do
          {:ok, value} ->
            # Promote to L1
            put_l1(key, value, :timer.minutes(5))
            {:ok, value}

          :miss ->
            :miss
        end
    end
  end

  @doc """
  Get value or compute and cache if missing.
  """
  def get_or_compute(key, ttl_ms, compute_fn) do
    case get(key) do
      {:ok, value} ->
        {:ok, value}

      :miss ->
        case compute_fn.() do
          {:ok, value} ->
            put(key, value, ttl_ms)
            {:ok, value}

          {:error, _} = error ->
            error
        end
    end
  end

  @doc """
  Put a value in both L1 and L2 cache.
  """
  def put(key, value, ttl_ms \\ :timer.minutes(15)) do
    put_l1(key, value, ttl_ms)
    put_l2(key, value, ttl_ms)
    :ok
  end

  @doc """
  Delete a key from all cache levels.
  """
  def delete(key) do
    delete_l1(key)
    delete_l2(key)
    broadcast_invalidation(key)
    :ok
  end

  @doc """
  Delete keys matching a pattern.
  """
  def delete_pattern(pattern) do
    Alem.Cache.Redis.command(["KEYS", pattern])
    |> case do
      {:ok, keys} when is_list(keys) ->
        Enum.each(keys, &delete/1)
        {:ok, length(keys)}

      _ ->
        {:ok, 0}
    end
  end

  @doc """
  Check if key exists.
  """
  def exists?(key) do
    case get(key) do
      {:ok, _} -> true
      :miss -> false
    end
  end

  @doc """
  Get TTL for a key.
  """
  def ttl(key) do
    Alem.Cache.Redis.command(["TTL", key])
  end

  @doc """
  Increment a counter.
  """
  def incr(key, amount \\ 1) do
    Alem.Cache.Redis.command(["INCRBY", key, amount])
  end

  @doc """
  Decrement a counter.
  """
  def decr(key, amount \\ 1) do
    Alem.Cache.Redis.command(["DECRBY", key, amount])
  end

  # ============================================================================
  # Hash Operations
  # ============================================================================

  def hget(key, field) do
    case Alem.Cache.Redis.command(["HGET", key, field]) do
      {:ok, nil} -> :miss
      {:ok, value} -> {:ok, deserialize(value)}
      error -> error
    end
  end

  def hset(key, field, value) do
    Alem.Cache.Redis.command(["HSET", key, field, serialize(value)])
  end

  def hgetall(key) do
    case Alem.Cache.Redis.command(["HGETALL", key]) do
      {:ok, pairs} when is_list(pairs) ->
        map = pairs
        |> Enum.chunk_every(2)
        |> Enum.map(fn [k, v] -> {k, deserialize(v)} end)
        |> Map.new()
        {:ok, map}

      error ->
        error
    end
  end

  def hmset(key, map) when is_map(map) do
    args = Enum.flat_map(map, fn {k, v} -> [k, serialize(v)] end)
    Alem.Cache.Redis.command(["HMSET", key | args])
  end

  # ============================================================================
  # Set Operations
  # ============================================================================

  def sadd(key, member) do
    Alem.Cache.Redis.command(["SADD", key, serialize(member)])
  end

  def smembers(key) do
    case Alem.Cache.Redis.command(["SMEMBERS", key]) do
      {:ok, members} -> {:ok, Enum.map(members, &deserialize/1)}
      error -> error
    end
  end

  def sismember?(key, member) do
    case Alem.Cache.Redis.command(["SISMEMBER", key, serialize(member)]) do
      {:ok, 1} -> true
      _ -> false
    end
  end

  # ============================================================================
  # Sorted Set Operations
  # ============================================================================

  def zadd(key, score, member) do
    Alem.Cache.Redis.command(["ZADD", key, score, serialize(member)])
  end

  def ztop(key, count) do
    case Alem.Cache.Redis.command(["ZREVRANGE", key, 0, count - 1, "WITHSCORES"]) do
      {:ok, results} -> {:ok, parse_zset_results(results)}
      error -> error
    end
  end

  def zbottom(key, count) do
    case Alem.Cache.Redis.command(["ZRANGE", key, 0, count - 1, "WITHSCORES"]) do
      {:ok, results} -> {:ok, parse_zset_results(results)}
      error -> error
    end
  end

  # ============================================================================
  # GenServer Callbacks
  # ============================================================================

  @impl true
  def init(_opts) do
    # Create L1 ETS table
    :ets.new(@l1_table, [:set, :public, :named_table, read_concurrency: true])

    # Schedule periodic cleanup
    Process.send_after(self(), :cleanup_l1, @l1_cleanup_interval)

    # Subscribe to invalidation channel
    {:ok, pubsub} = Alem.Cache.Redis.command(["SUBSCRIBE", "cache:invalidation"])

    {:ok, %{pubsub: pubsub}}
  end

  @impl true
  def handle_info(:cleanup_l1, state) do
    cleanup_expired_l1()
    Process.send_after(self(), :cleanup_l1, @l1_cleanup_interval)
    {:noreply, state}
  end

  @impl true
  def handle_info({:redis_message, _channel, key}, state) do
    delete_l1(key)
    {:noreply, state}
  end

  @impl true
  def handle_info(_msg, state) do
    {:noreply, state}
  end

  # ============================================================================
  # Private Functions
  # ============================================================================

  defp get_l1(key) do
    case :ets.lookup(@l1_table, key) do
      [{^key, value, expires_at}] ->
        if System.monotonic_time(:millisecond) < expires_at do
          {:ok, value}
        else
          :ets.delete(@l1_table, key)
          :miss
        end

      [] ->
        :miss
    end
  end

  defp get_l2(key) do
    case Alem.Cache.Redis.command(["GET", key]) do
      {:ok, nil} -> :miss
      {:ok, value} -> {:ok, deserialize(value)}
      {:error, _} -> :miss
    end
  end

  defp put_l1(key, value, ttl_ms) do
    expires_at = System.monotonic_time(:millisecond) + ttl_ms
    :ets.insert(@l1_table, {key, value, expires_at})
  end

  defp put_l2(key, value, ttl_ms) do
    ttl_seconds = div(ttl_ms, 1000)
    Alem.Cache.Redis.command(["SETEX", key, ttl_seconds, serialize(value)])
  end

  defp delete_l1(key) do
    :ets.delete(@l1_table, key)
  end

  defp delete_l2(key) do
    Alem.Cache.Redis.command(["DEL", key])
  end

  defp broadcast_invalidation(key) do
    Alem.Cache.Redis.command(["PUBLISH", "cache:invalidation", key])
  end

  defp cleanup_expired_l1 do
    now = System.monotonic_time(:millisecond)

    :ets.select_delete(@l1_table, [
      {{:_, :_, :"$1"}, [{:<, :"$1", now}], [true]}
    ])
  end

  defp serialize(value), do: :erlang.term_to_binary(value)

  defp deserialize(binary) when is_binary(binary) do
    try do
      :erlang.binary_to_term(binary)
    rescue
      _ -> binary
    end
  end
  defp deserialize(value), do: value

  defp parse_zset_results(results) do
    results
    |> Enum.chunk_every(2)
    |> Enum.map(fn [member, score] ->
      {deserialize(member), String.to_float(score)}
    end)
  end
end
