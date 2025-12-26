defmodule Alem.Workers.SyncNamespace do
  @moduledoc """
  Synchronize a namespace with external sources.
  """

  use Oban.Worker,
    queue: :sync,
    max_attempts: 3,
    priority: 2

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "source" => source} = args}) do
    Logger.info("[SyncNamespace] Syncing #{source} for #{user_id}")

    Alem.Namespace.ensure_started(user_id)
    Alem.Namespace.DataRouter.sync(user_id, String.to_atom(source), args)

    :ok
  end
end
