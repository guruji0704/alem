defmodule Alem.Search.Query do
  @moduledoc """
  Query parsing and tsquery building for full-text search.
  """

  @doc """
  Build a PostgreSQL tsquery from user input.
  Supports: simple words, phrases ("quoted"), OR operator, negation (-word), prefix (word*)
  """
  def build_tsquery(nil), do: ""
  def build_tsquery(""), do: ""
  def build_tsquery(input) when is_binary(input) do
    input
    |> sanitize()
    |> parse_tokens()
    |> build_query_string()
  end

  @doc """
  Build a prefix query for autocomplete.
  """
  def build_prefix_query(nil), do: ""
  def build_prefix_query(""), do: ""
  def build_prefix_query(input) when is_binary(input) do
    input
    |> sanitize()
    |> String.split(~r/\s+/, trim: true)
    |> Enum.map(&"#{&1}:*")
    |> Enum.join(" & ")
  end

  # ============================================================================
  # Private Functions
  # ============================================================================

  defp sanitize(input) do
    input
    |> String.replace(~r/[^\w\s\-"*]/, "")
    |> String.trim()
  end

  defp parse_tokens(input) do
    # Extract quoted phrases first
    {phrases, remaining} = extract_phrases(input)

    # Parse remaining words
    words = remaining
    |> String.split(~r/\s+/, trim: true)
    |> Enum.map(&parse_word/1)

    phrases ++ words
  end

  defp extract_phrases(input) do
    regex = ~r/"([^"]+)"/

    phrases = Regex.scan(regex, input)
    |> Enum.map(fn [_, phrase] -> {:phrase, phrase} end)

    remaining = Regex.replace(regex, input, "")

    {phrases, remaining}
  end

  defp parse_word(word) do
    cond do
      String.starts_with?(word, "-") ->
        {:not, String.trim_leading(word, "-")}

      String.upcase(word) == "OR" ->
        :or

      String.upcase(word) == "AND" ->
        :and

      String.ends_with?(word, "*") ->
        {:prefix, String.trim_trailing(word, "*")}

      true ->
        {:word, word}
    end
  end

  defp build_query_string(tokens) do
    tokens
    |> Enum.reduce({[], :and}, &process_token/2)
    |> elem(0)
    |> Enum.reverse()
    |> Enum.join(" ")
  end

  defp process_token(:or, {acc, _}), do: {acc, :or}
  defp process_token(:and, {acc, _}), do: {acc, :and}

  defp process_token({:phrase, phrase}, {acc, operator}) do
    words = String.split(phrase, ~r/\s+/, trim: true)
    phrase_query = words
    |> Enum.map(&"#{&1}")
    |> Enum.join(" <-> ")

    term = "(#{phrase_query})"
    {add_term(acc, term, operator), :and}
  end

  defp process_token({:not, word}, {acc, operator}) do
    term = "!#{word}"
    {add_term(acc, term, operator), :and}
  end

  defp process_token({:prefix, word}, {acc, operator}) do
    term = "#{word}:*"
    {add_term(acc, term, operator), :and}
  end

  defp process_token({:word, word}, {acc, operator}) do
    {add_term(acc, word, operator), :and}
  end

  defp add_term([], term, _operator), do: [term]
  defp add_term(acc, term, :or), do: ["| #{term}" | acc]
  defp add_term(acc, term, :and), do: ["& #{term}" | acc]
end
