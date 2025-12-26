defmodule Alem.Namespace.Agents.EmbeddingAgent do
  @moduledoc """
  Embedding Agent - Text Chunking and Vector Generation
  ======================================================

  The Embedding Agent is responsible for:
  1. Chunking documents into semantic segments
  2. Generating embeddings using AI models
  3. Storing vectors in the vector database
  4. Managing embedding updates and reindexing

  ## Chunking Strategies

  - **Fixed Size**: Split by character/token count with overlap
  - **Semantic**: Split by paragraphs, sections, or sentences
  - **Hybrid**: Combine fixed size with semantic boundaries

  ## Embedding Pipeline

  ```
  Document Text
       │
       ▼
  ┌─────────────┐     ┌─────────────┐     ┌─────────────┐
  │   Chunk     │ ──► │   Embed     │ ──► │   Store     │
  │   Text      │     │   Chunks    │     │   Vectors   │
  └─────────────┘     └─────────────┘     └─────────────┘
       │                    │                    │
       │                    │                    │
  Split into          Generate             Store in
  overlapping         vectors via          pgvector with
  chunks              OpenAI/Claude        metadata
  ```
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.Storage.VectorStore
  alias Alem.AI.Embeddings

  @type user_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :embedding_model,
    :chunk_size,
    :chunk_overlap,
    :batch_size,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :embedding_agent))
  end

  @doc """
  Generate embedding for a single text.
  """
  def embed_text(user_id, text) do
    GenServer.call(Registry.lookup!(user_id, :embedding_agent), {:embed_text, text}, 30_000)
  end

  @doc """
  Process a document: chunk it and generate embeddings.
  """
  def process_document(user_id, document_id, text, metadata \\ %{}) do
    GenServer.call(Registry.lookup!(user_id, :embedding_agent),
      {:process_document, document_id, text, metadata}, 120_000)
  end

  @doc """
  Reindex all chunks for a document.
  """
  def reindex_document(user_id, document_id) do
    GenServer.call(Registry.lookup!(user_id, :embedding_agent), {:reindex_document, document_id}, 120_000)
  end

  @doc """
  Get embedding stats.
  """
  def stats(user_id) do
    GenServer.call(Registry.lookup!(user_id, :embedding_agent), :stats)
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[EmbeddingAgent:#{user_id}] Starting embedding agent")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      embedding_model: config.ai.embedding_model,
      chunk_size: config.ai.chunk_size,
      chunk_overlap: config.ai.chunk_overlap,
      batch_size: config.agents.embedding.batch_size,
      stats: %{
        documents_processed: 0,
        chunks_created: 0,
        embeddings_generated: 0,
        total_tokens: 0
      }
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:embed_text, text}, _from, state) do
    result = generate_embedding(state, text)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:process_document, document_id, text, metadata}, _from, state) do
    case process_document_impl(state, document_id, text, metadata) do
      {:ok, chunk_count} ->
        new_stats = %{state.stats |
          documents_processed: state.stats.documents_processed + 1,
          chunks_created: state.stats.chunks_created + chunk_count
        }
        {:reply, {:ok, chunk_count}, %{state | stats: new_stats}}

      error ->
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:reindex_document, document_id}, _from, state) do
    result = reindex_document_impl(state, document_id)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, {:ok, state.stats}, state}
  end

  # ===========================================================================
  # Document Processing
  # ===========================================================================

  defp process_document_impl(state, document_id, text, metadata) do
    # Step 1: Chunk the document
    chunks = chunk_text(text, state.chunk_size, state.chunk_overlap)

    Logger.info("[EmbeddingAgent:#{state.user_id}] Document #{document_id}: #{length(chunks)} chunks")

    # Step 2: Generate embeddings in batches
    chunks_with_embeddings = chunks
    |> Enum.with_index()
    |> Enum.chunk_every(state.batch_size)
    |> Enum.flat_map(fn batch ->
      texts = Enum.map(batch, fn {chunk, _idx} -> chunk.text end)

      case generate_embeddings_batch(state, texts) do
        {:ok, embeddings} ->
          Enum.zip(batch, embeddings)
          |> Enum.map(fn {{chunk, idx}, embedding} ->
            %{
              chunk_id: "#{document_id}_chunk_#{idx}",
              document_id: document_id,
              text: chunk.text,
              embedding: embedding,
              metadata: Map.merge(metadata, %{
                chunk_index: idx,
                start_char: chunk.start_char,
                end_char: chunk.end_char
              })
            }
          end)

        {:error, reason} ->
          Logger.error("[EmbeddingAgent] Batch embedding failed: #{inspect(reason)}")
          []
      end
    end)

    # Step 3: Store in vector database
    case store_chunks(state, chunks_with_embeddings) do
      :ok -> {:ok, length(chunks_with_embeddings)}
      error -> error
    end
  end

  defp reindex_document_impl(state, document_id) do
    # Delete existing vectors
    :ok = VectorStore.delete_by_document(state.user_id, document_id)

    # Get document text from storage
    case Alem.Namespace.DataRouter.get_document(state.user_id, document_id) do
      {:ok, doc} ->
        process_document_impl(state, document_id, doc["extracted_text"], doc["metadata"] || %{})

      error -> error
    end
  end

  # ===========================================================================
  # Chunking
  # ===========================================================================

  defp chunk_text(text, chunk_size, overlap) do
    # Hybrid chunking: try to split at sentence boundaries
    sentences = split_into_sentences(text)

    chunks = build_chunks(sentences, chunk_size, overlap)

    chunks
    |> Enum.with_index()
    |> Enum.map(fn {chunk_text, _idx} ->
      start_char = find_start_position(text, chunk_text)
      %{
        text: chunk_text,
        start_char: start_char,
        end_char: start_char + String.length(chunk_text)
      }
    end)
  end

  defp split_into_sentences(text) do
    # Split on sentence boundaries
    text
    |> String.split(~r/(?<=[.!?])\s+(?=[A-Z])/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp build_chunks(sentences, chunk_size, overlap) do
    build_chunks_recursive(sentences, chunk_size, overlap, [], "")
  end

  defp build_chunks_recursive([], _chunk_size, _overlap, chunks, current) do
    if current != "" do
      Enum.reverse([String.trim(current) | chunks])
    else
      Enum.reverse(chunks)
    end
  end

  defp build_chunks_recursive([sentence | rest], chunk_size, overlap, chunks, current) do
    new_current = if current == "", do: sentence, else: current <> " " <> sentence

    if String.length(new_current) >= chunk_size do
      # Current chunk is full, start new one with overlap
      overlap_text = get_overlap_text(new_current, overlap)
      build_chunks_recursive(rest, chunk_size, overlap, [String.trim(new_current) | chunks], overlap_text)
    else
      build_chunks_recursive(rest, chunk_size, overlap, chunks, new_current)
    end
  end

  defp get_overlap_text(text, overlap_chars) do
    if String.length(text) > overlap_chars do
      String.slice(text, -overlap_chars, overlap_chars)
    else
      text
    end
  end

  defp find_start_position(full_text, chunk_text) do
    case :binary.match(full_text, String.slice(chunk_text, 0, 50)) do
      {start, _} -> start
      :nomatch -> 0
    end
  end

  # ===========================================================================
  # Embedding Generation
  # ===========================================================================

  defp generate_embedding(state, text) do
    case Embeddings.generate(text, %{model: state.embedding_model}) do
      {:ok, embedding} -> {:ok, embedding}
      error -> error
    end
  end

  defp generate_embeddings_batch(state, texts) do
    case Embeddings.generate_batch(texts, %{model: state.embedding_model}) do
      {:ok, embeddings} -> {:ok, embeddings}
      error -> error
    end
  end

  # ===========================================================================
  # Vector Storage
  # ===========================================================================

  defp store_chunks(state, chunks) do
    Enum.reduce_while(chunks, :ok, fn chunk, _acc ->
      case VectorStore.upsert(state.user_id, chunk) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end
end
