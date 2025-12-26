defmodule Alem.Search do
  @moduledoc """
  Full-text search using PostgreSQL tsvector.
  """

  import Ecto.Query
  alias Alem.Repo
  alias Alem.Search.{Query, Results}

  @default_per_page 20
  @max_per_page 100

  # ============================================================================
  # Unified Search
  # ============================================================================

  @doc """
  Search across multiple resource types.
  """
  def search(query_string, types, opts \\ []) do
    types = List.wrap(types)

    results = types
    |> Task.async_stream(fn type ->
      {type, search_type(type, query_string, opts)}
    end, timeout: 10_000)
    |> Enum.map(fn {:ok, result} -> result end)
    |> Map.new()

    combined_items = results
    |> Enum.flat_map(fn {type, result} ->
      Enum.map(result.items, &Map.put(&1, :type, type))
    end)
    |> Enum.sort_by(& &1.rank, :desc)
    |> Enum.take(opts[:limit] || 50)

    %Results{
      items: combined_items,
      total_count: Enum.sum(Enum.map(results, fn {_, r} -> r.total_count end)),
      grouped: results
    }
  end

  defp search_type(:vendors, query, opts), do: search_vendors(query, opts)
  defp search_type(:catalog, query, opts), do: search_catalog(query, opts)
  defp search_type(:procurements, query, opts), do: search_procurements(query, opts)

  # ============================================================================
  # Vendor Search
  # ============================================================================

  @doc """
  Search vendors with full-text search and filtering.
  """
  def search_vendors(query_string, opts \\ []) do
    page = opts[:page] || 1
    per_page = min(opts[:per_page] || @default_per_page, @max_per_page)
    offset = (page - 1) * per_page

    tsquery = Query.build_tsquery(query_string)

    base_query = from(v in "vendors",
      prefix: "core",
      join: o in "organizations", on: v.organization_id == o.id,
      where: v.status == "active"
    )

    filtered_query = base_query
    |> apply_vendor_filters(opts[:filters] || %{})

    search_query = if query_string && query_string != "" do
      filtered_query
      |> where([v, o], fragment("? @@ to_tsquery('alem_search', ?)", v.search_vector, ^tsquery))
      |> select([v, o], %{
        id: v.id,
        organization_id: v.organization_id,
        organization_name: o.name,
        vendor_types: v.vendor_types,
        trust_tier: v.trust_tier,
        trust_score: v.trust_score,
        capabilities: v.capabilities,
        rank: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", v.search_vector, ^tsquery)
      })
      |> order_by([v], [desc: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", v.search_vector, ^tsquery)])
    else
      filtered_query
      |> select([v, o], %{
        id: v.id,
        organization_id: v.organization_id,
        organization_name: o.name,
        vendor_types: v.vendor_types,
        trust_tier: v.trust_tier,
        trust_score: v.trust_score,
        capabilities: v.capabilities,
        rank: 1.0
      })
      |> order_by([v], [desc: v.trust_score])
    end

    # Get total count
    count_query = from(q in subquery(search_query), select: count())
    total_count = Repo.one(count_query)

    # Get paginated results
    items = search_query
    |> limit(^per_page)
    |> offset(^offset)
    |> Repo.all()

    # Get facets if requested
    facets = if opts[:facets] do
      build_vendor_facets(filtered_query)
    else
      %{}
    end

    %Results{
      items: items,
      total_count: total_count,
      page: page,
      per_page: per_page,
      total_pages: ceil(total_count / per_page),
      facets: facets,
      query: query_string
    }
  end

  defp apply_vendor_filters(query, filters) do
    query
    |> filter_by(:vendor_types, filters["vendor_types"])
    |> filter_by(:trust_tier, filters["trust_tier"])
    |> filter_by_jsonb(:service_categories, filters["service_categories"])
    |> filter_by_jsonb(:certifications, filters["certifications"])
    |> filter_by_jsonb(:cloud_partnerships, filters["cloud_partnerships"])
    |> filter_by_jsonb(:geographic_coverage, filters["geographic_coverage"])
  end

  defp filter_by(query, _field, nil), do: query
  defp filter_by(query, _field, []), do: query
  defp filter_by(query, :vendor_types, types) do
    where(query, [v], fragment("? && ?", v.vendor_types, ^types))
  end
  defp filter_by(query, :trust_tier, tiers) when is_list(tiers) do
    where(query, [v], v.trust_tier in ^tiers)
  end
  defp filter_by(query, :trust_tier, tier) do
    where(query, [v], v.trust_tier == ^tier)
  end

  defp filter_by_jsonb(query, _path, nil), do: query
  defp filter_by_jsonb(query, _path, []), do: query
  defp filter_by_jsonb(query, :service_categories, categories) do
    where(query, [v], fragment("?->'service_categories' ?| ?", v.capabilities, ^categories))
  end
  defp filter_by_jsonb(query, :certifications, certs) do
    where(query, [v], fragment("?->'types' ?| ?", v.certifications, ^certs))
  end
  defp filter_by_jsonb(query, :cloud_partnerships, partners) do
    where(query, [v], fragment("? ?| ?", v.cloud_partnerships, ^partners))
  end
  defp filter_by_jsonb(query, :geographic_coverage, regions) do
    where(query, [v], fragment("?->'geographic_coverage' ?| ?", v.capabilities, ^regions))
  end

  defp build_vendor_facets(query) do
    %{
      vendor_types: get_array_facet(query, :vendor_types),
      trust_tier: get_field_facet(query, :trust_tier)
    }
  end

  defp get_array_facet(query, field) do
    from(v in subquery(query),
      select: {fragment("unnest(?)", field(v, ^field)), count()},
      group_by: fragment("1")
    )
    |> Repo.all()
    |> Map.new()
  end

  defp get_field_facet(query, field) do
    from(v in subquery(query),
      select: {field(v, ^field), count()},
      group_by: ^field
    )
    |> Repo.all()
    |> Map.new()
  end

  # ============================================================================
  # Catalog Search
  # ============================================================================

  @doc """
  Search catalog items.
  """
  def search_catalog(query_string, opts \\ []) do
    page = opts[:page] || 1
    per_page = min(opts[:per_page] || @default_per_page, @max_per_page)
    offset = (page - 1) * per_page

    tsquery = Query.build_tsquery(query_string)

    base_query = from(ci in "catalog_items",
      prefix: "catalog",
      join: vc in "vendor_catalogs", on: ci.catalog_id == vc.id,
      where: ci.status == "active" and vc.status == "active"
    )

    filtered_query = base_query
    |> apply_catalog_filters(opts[:filters] || %{})

    search_query = if query_string && query_string != "" do
      filtered_query
      |> where([ci], fragment("? @@ to_tsquery('alem_search', ?)", ci.search_vector, ^tsquery))
      |> select([ci, vc], %{
        id: ci.id,
        vendor_sku: ci.vendor_sku,
        name: ci.name,
        description: ci.description,
        category: ci.category,
        subcategory: ci.subcategory,
        pricing: ci.pricing,
        vendor_id: vc.vendor_id,
        rank: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", ci.search_vector, ^tsquery)
      })
      |> order_by([ci], [desc: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", ci.search_vector, ^tsquery)])
    else
      filtered_query
      |> select([ci, vc], %{
        id: ci.id,
        vendor_sku: ci.vendor_sku,
        name: ci.name,
        description: ci.description,
        category: ci.category,
        subcategory: ci.subcategory,
        pricing: ci.pricing,
        vendor_id: vc.vendor_id,
        rank: 1.0
      })
      |> order_by([ci], [asc: ci.name])
    end

    count_query = from(q in subquery(search_query), select: count())
    total_count = Repo.one(count_query)

    items = search_query
    |> limit(^per_page)
    |> offset(^offset)
    |> Repo.all()

    %Results{
      items: items,
      total_count: total_count,
      page: page,
      per_page: per_page,
      total_pages: ceil(total_count / per_page),
      query: query_string
    }
  end

  defp apply_catalog_filters(query, filters) do
    query
    |> maybe_filter(:category, filters["category"])
    |> maybe_filter(:subcategory, filters["subcategory"])
    |> maybe_filter_price_range(filters["price_min"], filters["price_max"])
  end

  defp maybe_filter(query, _field, nil), do: query
  defp maybe_filter(query, field, value) do
    where(query, [ci], field(ci, ^field) == ^value)
  end

  defp maybe_filter_price_range(query, nil, nil), do: query
  defp maybe_filter_price_range(query, min, max) do
    query
    |> then(fn q ->
      if min, do: where(q, [ci], fragment("(?->>'base_price')::numeric >= ?", ci.pricing, ^min)), else: q
    end)
    |> then(fn q ->
      if max, do: where(q, [ci], fragment("(?->>'base_price')::numeric <= ?", ci.pricing, ^max)), else: q
    end)
  end

  # ============================================================================
  # Procurement Search
  # ============================================================================

  @doc """
  Search procurements (organization-scoped).
  """
  def search_procurements(query_string, opts \\ []) do
    organization_id = opts[:organization_id] || raise "organization_id required"
    page = opts[:page] || 1
    per_page = min(opts[:per_page] || @default_per_page, @max_per_page)
    offset = (page - 1) * per_page

    tsquery = Query.build_tsquery(query_string)

    base_query = from(p in "procurements",
      prefix: "procurement",
      where: p.organization_id == ^organization_id
    )

    filtered_query = base_query
    |> apply_procurement_filters(opts[:filters] || %{})

    search_query = if query_string && query_string != "" do
      filtered_query
      |> where([p], fragment("? @@ to_tsquery('alem_search', ?)", p.search_vector, ^tsquery))
      |> select([p], %{
        id: p.id,
        reference_number: p.reference_number,
        title: p.title,
        procurement_type: p.procurement_type,
        status: p.status,
        categories: p.categories,
        budget_min: p.budget_min,
        budget_max: p.budget_max,
        target_response_date: p.target_response_date,
        rank: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", p.search_vector, ^tsquery)
      })
      |> order_by([p], [desc: fragment("ts_rank_cd(?, to_tsquery('alem_search', ?))", p.search_vector, ^tsquery)])
    else
      filtered_query
      |> select([p], %{
        id: p.id,
        reference_number: p.reference_number,
        title: p.title,
        procurement_type: p.procurement_type,
        status: p.status,
        categories: p.categories,
        budget_min: p.budget_min,
        budget_max: p.budget_max,
        target_response_date: p.target_response_date,
        rank: 1.0
      })
      |> order_by([p], [desc: p.inserted_at])
    end

    count_query = from(q in subquery(search_query), select: count())
    total_count = Repo.one(count_query)

    items = search_query
    |> limit(^per_page)
    |> offset(^offset)
    |> Repo.all()

    %Results{
      items: items,
      total_count: total_count,
      page: page,
      per_page: per_page,
      total_pages: ceil(total_count / per_page),
      query: query_string
    }
  end

  defp apply_procurement_filters(query, filters) do
    query
    |> maybe_filter(:status, filters["status"])
    |> maybe_filter(:procurement_type, filters["procurement_type"])
    |> maybe_filter_categories(filters["categories"])
    |> maybe_filter_date_range(filters["date_from"], filters["date_to"])
  end

  defp maybe_filter_categories(query, nil), do: query
  defp maybe_filter_categories(query, []), do: query
  defp maybe_filter_categories(query, categories) do
    where(query, [p], fragment("? && ?", p.categories, ^categories))
  end

  defp maybe_filter_date_range(query, nil, nil), do: query
  defp maybe_filter_date_range(query, from, to) do
    query
    |> then(fn q ->
      if from, do: where(q, [p], p.target_response_date >= ^from), else: q
    end)
    |> then(fn q ->
      if to, do: where(q, [p], p.target_response_date <= ^to), else: q
    end)
  end

  # ============================================================================
  # Autocomplete
  # ============================================================================

  @doc """
  Get autocomplete suggestions.
  """
  def suggest(type, prefix, opts \\ []) do
    limit = opts[:limit] || 10

    case type do
      :vendors -> suggest_vendors(prefix, limit)
      :catalog -> suggest_catalog(prefix, limit)
      :procurements -> suggest_procurements(prefix, limit, opts[:organization_id])
    end
  end

  defp suggest_vendors(prefix, limit) do
    tsquery = Query.build_prefix_query(prefix)

    from(v in "vendors",
      prefix: "core",
      join: o in "organizations", on: v.organization_id == o.id,
      where: v.status == "active",
      where: fragment("? @@ to_tsquery('alem_search', ?)", v.search_vector, ^tsquery),
      select: %{
        id: v.id,
        text: o.name,
        type: "vendor",
        metadata: %{trust_tier: v.trust_tier}
      },
      order_by: [desc: v.trust_score],
      limit: ^limit
    )
    |> Repo.all()
  end

  defp suggest_catalog(prefix, limit) do
    tsquery = Query.build_prefix_query(prefix)

    from(ci in "catalog_items",
      prefix: "catalog",
      where: ci.status == "active",
      where: fragment("? @@ to_tsquery('alem_search', ?)", ci.search_vector, ^tsquery),
      select: %{
        id: ci.id,
        text: ci.name,
        type: "catalog_item",
        metadata: %{category: ci.category, sku: ci.vendor_sku}
      },
      limit: ^limit
    )
    |> Repo.all()
  end

  defp suggest_procurements(prefix, limit, organization_id) do
    tsquery = Query.build_prefix_query(prefix)

    from(p in "procurements",
      prefix: "procurement",
      where: p.organization_id == ^organization_id,
      where: fragment("? @@ to_tsquery('alem_search', ?)", p.search_vector, ^tsquery),
      select: %{
        id: p.id,
        text: p.title,
        type: "procurement",
        metadata: %{reference: p.reference_number, status: p.status}
      },
      limit: ^limit
    )
    |> Repo.all()
  end
end
