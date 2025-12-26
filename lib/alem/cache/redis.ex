defmodule Alem.Cache.Redis do
  @moduledoc """
  Redis connection pool manager.
  """

  use Supervisor

  @pool_name :redis_pool

  def start_link(opts \\ []) do
    Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    config = Application.get_env(:alem, __MODULE__, [])

    pool_opts = [
      name: {:local, @pool_name},
      worker_module: Redix,
      size: config[:pool_size] || 10,
      max_overflow: config[:max_overflow] || 5
    ]

    redis_opts = [
      host: config[:host] || "localhost",
      port: config[:port] || 6379,
      password: config[:password],
      database: config[:database] || 0,
      ssl: config[:ssl] || false,
      socket_opts: []
    ]

    children = [
      :poolboy.child_spec(@pool_name, pool_opts, redis_opts)
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end

  @doc """
  Execute a Redis command.
  """
  def command(command) do
    :poolboy.transaction(@pool_name, fn conn ->
      Redix.command(conn, command)
    end)
  end

  @doc """
  Execute multiple commands in a pipeline.
  """
  def pipeline(commands) do
    :poolboy.transaction(@pool_name, fn conn ->
      Redix.pipeline(conn, commands)
    end)
  end

  @doc """
  Execute commands in a transaction.
  """
  def transaction(commands) do
    :poolboy.transaction(@pool_name, fn conn ->
      Redix.transaction_pipeline(conn, commands)
    end)
  end

  # Convenience functions

  def get(key), do: command(["GET", key])
  def set(key, value), do: command(["SET", key, value])
  def setex(key, seconds, value), do: command(["SETEX", key, seconds, value])
  def del(key), do: command(["DEL", key])
  def exists(key), do: command(["EXISTS", key])
  def expire(key, seconds), do: command(["EXPIRE", key, seconds])
  def ttl(key), do: command(["TTL", key])
  def incr(key), do: command(["INCR", key])
  def decr(key), do: command(["DECR", key])
  def incrby(key, amount), do: command(["INCRBY", key, amount])

  # Hash operations
  def hget(key, field), do: command(["HGET", key, field])
  def hset(key, field, value), do: command(["HSET", key, field, value])
  def hmset(key, map) when is_map(map) do
    args = Enum.flat_map(map, fn {k, v} -> [to_string(k), to_string(v)] end)
    command(["HMSET", key | args])
  end
  def hgetall(key), do: command(["HGETALL", key])
  def hdel(key, field), do: command(["HDEL", key, field])
  def hincrby(key, field, amount), do: command(["HINCRBY", key, field, amount])

  # Set operations
  def sadd(key, member), do: command(["SADD", key, member])
  def srem(key, member), do: command(["SREM", key, member])
  def smembers(key), do: command(["SMEMBERS", key])
  def sismember(key, member), do: command(["SISMEMBER", key, member])

  # Sorted set operations
  def zadd(key, score, member), do: command(["ZADD", key, score, member])
  def zrange(key, start, stop), do: command(["ZRANGE", key, start, stop])
  def zrevrange(key, start, stop), do: command(["ZREVRANGE", key, start, stop])
  def zrangebyscore(key, min, max), do: command(["ZRANGEBYSCORE", key, min, max])
  def zrem(key, member), do: command(["ZREM", key, member])
  def zscore(key, member), do: command(["ZSCORE", key, member])

  # List operations
  def lpush(key, value), do: command(["LPUSH", key, value])
  def rpush(key, value), do: command(["RPUSH", key, value])
  def lpop(key), do: command(["LPOP", key])
  def rpop(key), do: command(["RPOP", key])
  def lrange(key, start, stop), do: command(["LRANGE", key, start, stop])
  def llen(key), do: command(["LLEN", key])

  # Key scanning
  def scan(cursor, opts \\ []) do
    args = ["SCAN", cursor]
    args = if opts[:match], do: args ++ ["MATCH", opts[:match]], else: args
    args = if opts[:count], do: args ++ ["COUNT", opts[:count]], else: args
    command(args)
  end

  def keys(pattern), do: command(["KEYS", pattern])

  # Pub/Sub
  def publish(channel, message), do: command(["PUBLISH", channel, message])
end
