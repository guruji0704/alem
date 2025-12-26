defmodule Alem.Workers.GenerateEmbeddings do
  @moduledoc """
  Generate embeddings for a document's text content.

  This worker:
  1. Retrieves the document from storage
  2. Chunks the text
  3. Generates embeddings in batches
  4. Stores vectors in the vector database
  5. Updates document status
  """

  use Oban.Worker,
    queue: :embedding,
    max_attempts: 3,
    priority: 2

  require Logger

  alias Alem.Namespace.Agents.EmbeddingAgent
  alias Alem.Namespace.DataRouter

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "document_id" => doc_id, "text" => text}}) do
    Logger.info("[GenerateEmbeddings] Processing #{doc_id} for user #{user_id}")

    # Ensure namespace is started
    Alem.Namespace.ensure_started(user_id)

    # Process document through embedding agent
    case EmbeddingAgent.process_document(user_id, doc_id, text, %{}) do
      {:ok, chunk_count} ->
        Logger.info("[GenerateEmbeddings] Created #{chunk_count} chunks for #{doc_id}")

        # Update document status
        DataRouter.update_document(user_id, doc_id, %{
          "status" => "ready",
          "chunk_count" => chunk_count,
          "embedded_at" => DateTime.utc_now() |> DateTime.to_iso8601()
        })

        :ok

      {:error, reason} ->
        Logger.error("[GenerateEmbeddings] Failed: #{inspect(reason)}")
        {:error, reason}
    end
  end
end
