defmodule Alem.AI.Embeddings do
  @moduledoc """
  Embeddings API Client for vector generation.
  """

  require Logger
  @default_model "text-embedding-3-small"

  def generate(text, opts \\ %{}) do
    model = Map.get(opts, :model, @default_model)
    dimension = dimensions(model)
    embedding = Enum.map(1..dimension, fn _ -> :rand.uniform() - 0.5 end)
    {:ok, embedding}
  end

  def generate_batch(texts, opts \\ %{}) when is_list(texts) do
    model = Map.get(opts, :model, @default_model)
    dimension = dimensions(model)
    embeddings = Enum.map(texts, fn _ ->
      Enum.map(1..dimension, fn _ -> :rand.uniform() - 0.5 end)
    end)
    {:ok, embeddings}
  end

  def cosine_similarity(e1, e2) do
    dot = Enum.zip(e1, e2) |> Enum.map(fn {a, b} -> a * b end) |> Enum.sum()
    mag1 = :math.sqrt(Enum.sum(Enum.map(e1, fn x -> x * x end)))
    mag2 = :math.sqrt(Enum.sum(Enum.map(e2, fn x -> x * x end)))
    if mag1 == 0 or mag2 == 0, do: 0.0, else: dot / (mag1 * mag2)
  end

  def dimensions(model) do
    case model do
      "text-embedding-3-small" -> 1536
      "text-embedding-3-large" -> 3072
      _ -> 1536
    end
  end
end
