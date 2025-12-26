defmodule Alem.Search.Results do
  @moduledoc """
  Search results struct.
  """

  defstruct [
    :items,
    :total_count,
    :page,
    :per_page,
    :total_pages,
    :facets,
    :query,
    :duration_ms,
    :grouped
  ]

  @type t :: %__MODULE__{
    items: list(),
    total_count: non_neg_integer(),
    page: pos_integer(),
    per_page: pos_integer(),
    total_pages: non_neg_integer(),
    facets: map(),
    query: String.t(),
    duration_ms: non_neg_integer(),
    grouped: map()
  }

  def empty?(results), do: results.total_count == 0

  def has_next_page?(results) do
    results.page < results.total_pages
  end

  def has_prev_page?(results) do
    results.page > 1
  end

  def page_range(results, window \\ 5) do
    start_page = max(1, results.page - div(window, 2))
    end_page = min(results.total_pages, start_page + window - 1)
    start_page = max(1, end_page - window + 1)

    start_page..end_page
  end
end
