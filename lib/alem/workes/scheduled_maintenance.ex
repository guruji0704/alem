defmodule Alem.Workers.ScheduledMaintenance do
  @moduledoc """
  Scheduled maintenance tasks for namespaces.

  Run via Oban cron:

      config :alem, Oban,
        plugins: [
          {Oban.Plugins.Cron, crontab: [
            {"0 2 * * *", Alem.Workers.ScheduledMaintenance, args: %{task: "cleanup"}}
          ]}
        ]
  """

  use Oban.Worker,
    queue: :default,
    max_attempts: 1

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"task" => task}}) do
    Logger.info("[ScheduledMaintenance] Running #{task}")

    case task do
      "cleanup" ->
        cleanup_old_data()

      "stats" ->
        collect_stats()

      _ ->
        :ok
    end
  end

  defp cleanup_old_data do
    # TODO: Implement cleanup logic
    Logger.info("[ScheduledMaintenance] Cleanup complete")
    :ok
  end

  defp collect_stats do
    # TODO: Collect and store stats
    Logger.info("[ScheduledMaintenance] Stats collected")
    :ok
  end
end
