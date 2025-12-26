defmodule Alem.Workers.IngestFromSource do
  @moduledoc """
  Ingest a document from an external source (S3, Drive, etc).
  """

  use Oban.Worker,
    queue: :ingestion,
    max_attempts: 3,
    priority: 1

  require Logger

  alias Alem.Storage.ObjectStore
  alias Alem.Namespace.DataRouter

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "source" => source, "key" => key} = args}) do
    Logger.info("[IngestFromSource] Ingesting #{key} from #{source} for #{user_id}")

    bucket = args["bucket"]

    case source do
      "s3" ->
        ingest_from_s3(user_id, bucket, key)

      "drive" ->
        ingest_from_drive(user_id, args["file_id"])

      _ ->
        {:error, :unsupported_source}
    end
  end

  defp ingest_from_s3(user_id, bucket, key) do
    case ObjectStore.get(bucket, key) do
      {:ok, content} ->
        filename = Path.basename(key)

        DataRouter.ingest(user_id, %{
          filename: filename,
          content: content,
          content_type: MIME.from_path(filename),
          metadata: %{
            source: "s3",
            original_key: key,
            bucket: bucket
          }
        })

      error -> error
    end
  end

  defp ingest_from_drive(_user_id, _file_id) do
    # TODO: Implement Google Drive ingestion
    {:error, :not_implemented}
  end
end
