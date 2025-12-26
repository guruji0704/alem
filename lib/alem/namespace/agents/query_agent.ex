defmodule Alem.Namespace.Agents.QueryAgent do
  @moduledoc """
  Query Agent - RAG Query Processing and Answer Synthesis
  ========================================================

  The Query Agent handles the complete RAG query pipeline:
  1. Query Understanding and Parsing
  2. Query Expansion
  3. Context Assembly
  4. Answer Synthesis with Citations
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.AI.Claude

  @type user_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :conversation_history,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :query_agent))
  end

  def parse_query(user_id, query) do
    GenServer.call(Registry.lookup!(user_id, :query_agent), {:parse_query, query})
  end

  def synthesize(user_id, question, chunks) do
    GenServer.call(Registry.lookup!(user_id, :query_agent), {:synthesize, question, chunks}, 60_000)
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[QueryAgent:#{user_id}] Starting query agent")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      conversation_history: [],
      stats: %{queries_processed: 0, avg_response_time_ms: 0}
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:parse_query, query}, _from, state) do
    result = do_parse_query(state, query)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:synthesize, question, chunks}, _from, state) do
    start_time = System.monotonic_time(:millisecond)
    result = do_synthesize(state, question, chunks)
    elapsed = System.monotonic_time(:millisecond) - start_time

    new_count = state.stats.queries_processed + 1
    new_avg = (state.stats.avg_response_time_ms * state.stats.queries_processed + elapsed) / new_count
    new_stats = %{state.stats | queries_processed: new_count, avg_response_time_ms: new_avg}

    {:reply, result, %{state | stats: new_stats}}
  end

  # ===========================================================================
  # Query Parsing
  # ===========================================================================

  defp do_parse_query(_state, query) do
    parsed = %{
      original_query: query,
      query_text: query,
      intent: detect_intent(query),
      entities: extract_entities(query),
      query_type: detect_query_type(query),
      search_terms: generate_search_terms(query),
      timestamp: DateTime.utc_now()
    }
    {:ok, parsed}
  end

  defp detect_intent(query) do
    query_lower = String.downcase(query)
    cond do
      String.starts_with?(query_lower, ["what", "who", "where", "when", "why", "how"]) -> :question
      String.starts_with?(query_lower, ["find", "search", "look for", "show me"]) -> :search
      String.starts_with?(query_lower, ["summarize", "summary", "brief"]) -> :summarize
      String.starts_with?(query_lower, ["compare", "difference", "versus"]) -> :compare
      true -> :general
    end
  end

  defp detect_query_type(query) do
    query_lower = String.downcase(query)
    cond do
      String.contains?(query_lower, ["how many", "count", "number of"]) -> :factual
      String.contains?(query_lower, ["why", "explain", "reason"]) -> :analytical
      String.contains?(query_lower, ["summarize", "overview", "brief"]) -> :summary
      String.contains?(query_lower, ["compare", "difference", "similar"]) -> :comparison
      true -> :factual
    end
  end

  defp extract_entities(query) do
    %{
      quoted: Regex.scan(~r/"([^"]+)"/, query) |> Enum.map(fn [_, match] -> match end),
      capitalized: Regex.scan(~r/\b[A-Z][a-z]+(?:\s+[A-Z][a-z]+)*\b/, query) |> Enum.map(fn [match] -> match end),
      dates: Regex.scan(~r/\b\d{4}[-\/]\d{2}[-\/]\d{2}\b/, query) |> Enum.map(fn [match] -> match end),
      numbers: Regex.scan(~r/\$?[\d,]+(?:\.\d{2})?%?/, query) |> Enum.map(fn [match] -> match end)
    }
  end

  defp generate_search_terms(query) do
    stop_words = ~w(the a an is are was were be been being have has had do does did will would could should may might must shall can need)

    query
    |> String.downcase()
    |> String.replace(~r/[^\w\s]/, " ")
    |> String.split()
    |> Enum.reject(fn word -> word in stop_words or String.length(word) < 3 end)
    |> Enum.uniq()
  end

  # ===========================================================================
  # Answer Synthesis
  # ===========================================================================

  defp do_synthesize(state, question, chunks) do
    context = build_context(chunks)
    prompt = build_synthesis_prompt(question, context)

    case Claude.complete(prompt, %{
      model: state.config.ai.llm_model,
      max_tokens: 2000,
      temperature: 0.7
    }) do
      {:ok, response} ->
        answer = parse_llm_response(response, chunks)
        {:ok, answer}
      {:error, reason} ->
        Logger.error("[QueryAgent:#{state.user_id}] LLM call failed: #{inspect(reason)}")
        {:error, :synthesis_failed}
    end
  end

  defp build_context(chunks) do
    chunks
    |> Enum.with_index(1)
    |> Enum.map(fn {chunk, idx} ->
      "[Source #{idx}] (Document: #{chunk.document[:filename] || "Unknown"})\n#{chunk.text}"
    end)
    |> Enum.join("\n\n---\n\n")
  end

  defp build_synthesis_prompt(question, context) do
    """
    You are a helpful assistant answering questions based on the provided context.

    CONTEXT:
    #{context}

    QUESTION: #{question}

    INSTRUCTIONS:
    1. Answer the question based ONLY on the provided context
    2. If the context doesn't contain enough information, say so
    3. Cite sources using [Source N] format
    4. Be concise but thorough

    ANSWER:
    """
  end

  defp parse_llm_response(response, chunks) do
    answer_text = response.content

    cited_sources = Regex.scan(~r/\[Source (\d+)\]/, answer_text)
    |> Enum.map(fn [_, num] -> String.to_integer(num) end)
    |> Enum.uniq()

    confidence = calculate_confidence(answer_text, cited_sources, chunks)

    %{
      text: answer_text,
      confidence: confidence,
      cited_sources: cited_sources,
      chunks_used: length(cited_sources),
      total_chunks: length(chunks)
    }
  end

  defp calculate_confidence(answer_text, cited_sources, chunks) do
    cond do
      String.contains?(String.downcase(answer_text), ["i don't know", "not enough information"]) -> 0.2
      length(cited_sources) == 0 -> 0.3
      length(cited_sources) >= 3 and length(chunks) >= 3 -> 0.9
      length(cited_sources) >= 2 -> 0.8
      length(cited_sources) == 1 -> 0.6
      true -> 0.5
    end
  end
end
