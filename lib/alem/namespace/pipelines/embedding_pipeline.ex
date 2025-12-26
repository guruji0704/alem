defmodule Alem.Namespace.Pipelines.EmbeddingPipeline do
  @moduledoc """
  Broadway pipeline for embedding generation.
  Batches chunks for efficient API calls.
  """

  use Broadway
  require Logger

  alias Alem.Namespace.Agents.EmbeddingAgent
  alias Alem.Storage.VectorStore

  @impl true
  def handle_message(:default, message, context) do
    # Each message is a chunk to embed
    chunk = message.data

    # Pass through to batcher for batched embedding
    message
    |> Broadway.Message.put_batcher(:embed)
  end

  @impl true
  def handle_batch(:embed, messages, _batch_info, context) do
    user_id = context.user_id

    Logger.debug("[EmbeddingPipeline:#{user_id}] Embedding batch of #{length(messages)} chunks")

    # Extract texts from messages
    texts = Enum.map(messages, fn m -> m.data.text end)

    # Generate embeddings in batch
    case Alem.AI.Embeddings.generate_batch(texts, %{
      model: context.config.ai.embedding_model
    }) do
      {:ok, embeddings} ->
        # Store each chunk with its embedding
        Enum.zip(messages, embeddings)
        |> Enum.each(fn {message, embedding} ->
          chunk = message.data
          VectorStore.upsert(user_id, %{
            chunk_id: chunk.chunk_id,
            document_id: chunk.document_id,
            text: chunk.text,
            embedding: embedding,
            metadata: chunk.metadata
          })
        end)

        messages

      {:error, reason} ->
        Logger.error("[EmbeddingPipeline:#{user_id}] Batch embedding failed: #{inspect(reason)}")
        Enum.map(messages, &Broadway.Message.failed(&1, reason))
    end
  end
end
