defmodule Alem.Workers.CoordinatedTask do
  @moduledoc """
  Execute coordinated multi-agent tasks.
  """

  use Oban.Worker,
    queue: :ai,
    max_attempts: 2,
    priority: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "task" => task} = args}) do
    Logger.info("[CoordinatedTask] Running #{task} for #{user_id}")

    Alem.Namespace.ensure_started(user_id)

    case task do
      "full_reindex" ->
        reindex_all_documents(user_id)

      "analyze_corpus" ->
        analyze_corpus(user_id, args["params"] || %{})

      "build_knowledge_graph" ->
        build_knowledge_graph(user_id)

      _ ->
        {:error, :unknown_task}
    end
  end

  defp reindex_all_documents(user_id) do
    Logger.info("[CoordinatedTask] Starting full reindex for #{user_id}")

    case Alem.Namespace.DataRouter.list_documents(user_id, limit: 1000) do
      {:ok, documents} ->
        Enum.each(documents, fn doc ->
          %{user_id: user_id, document_id: doc["_id"], text: doc["extracted_text"]}
          |> Alem.Workers.GenerateEmbeddings.new()
          |> Oban.insert()
        end)

        Logger.info("[CoordinatedTask] Queued #{length(documents)} documents for reindexing")
        :ok

      error -> error
    end
  end

  defp analyze_corpus(user_id, _params) do
    Logger.info("[CoordinatedTask] Analyzing corpus for #{user_id}")
    # TODO: Implement corpus analysis
    :ok
  end

  defp build_knowledge_graph(user_id) do
    Logger.info("[CoordinatedTask] Building knowledge graph for #{user_id}")

    case Alem.Namespace.DataRouter.list_documents(user_id, limit: 1000) do
      {:ok, documents} ->
        Enum.each(documents, fn doc ->
          Alem.Namespace.Agents.KnowledgeGraphAgent.extract_knowledge(
            user_id,
            doc["_id"],
            doc["extracted_text"]
          )
        end)
        :ok

      error -> error
    end
  end
end
