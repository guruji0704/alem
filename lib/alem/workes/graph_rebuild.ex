defmodule Alem.Workers.GraphRebuild do
  @moduledoc """
  Rebuild the knowledge graph for a namespace.
  """

  use Oban.Worker,
    queue: :ai,
    max_attempts: 1,
    priority: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    Logger.info("[GraphRebuild] Rebuilding graph for #{user_id}")

    Alem.Namespace.ensure_started(user_id)

    # Clear existing graph
    # Then rebuild from all documents
    case Alem.Namespace.DataRouter.list_documents(user_id, limit: 1000) do
      {:ok, documents} ->
        Enum.each(documents, fn doc ->
          Alem.Namespace.Agents.KnowledgeGraphAgent.extract_knowledge(
            user_id,
            doc["_id"],
            doc["extracted_text"]
          )
        end)

        Logger.info("[GraphRebuild] Processed #{length(documents)} documents")
        :ok

      error -> error
    end
  end
end
