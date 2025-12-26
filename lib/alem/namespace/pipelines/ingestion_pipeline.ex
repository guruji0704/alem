defmodule Alem.Namespace.Pipelines.IngestionPipeline do
  @moduledoc """
  Broadway pipeline for document ingestion.
  """

  use Broadway
  require Logger

  alias Alem.Namespace.{DataRouter, AgentCoordinator}

  @impl true
  def handle_message(:default, message, context) do
    user_id = context.user_id
    document = message.data

    Logger.debug("[IngestionPipeline:#{user_id}] Processing document: #{document[:filename]}")

    # Extract content
    case AgentCoordinator.send_task(user_id, :ingestion, {:extract, document}) do
      {:ok, extracted} ->
        message
        |> Broadway.Message.update_data(fn _ ->
          Map.merge(document, %{extracted: extracted})
        end)
        |> Broadway.Message.put_batcher(:store)

      {:error, reason} ->
        Broadway.Message.failed(message, reason)
    end
  end

  @impl true
  def handle_batch(:store, messages, _batch_info, context) do
    user_id = context.user_id

    Logger.debug("[IngestionPipeline:#{user_id}] Storing batch of #{length(messages)} documents")

    # Store all documents in batch
    Enum.each(messages, fn message ->
      document = message.data
      DataRouter.ingest(user_id, document)
    end)

    messages
  end
end
