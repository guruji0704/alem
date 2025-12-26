
defmodule Alem.AI.ClaudeBehaviour do
  @moduledoc """
  Behaviour for Claude API client (for testing with Mox).
  """

  @callback complete(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback complete_messages(list(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback tool_use(String.t(), list(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback stream(String.t(), function(), keyword()) :: {:ok, pid()} | {:error, term()}
end
