defmodule Alem.Namespace.Agents.KnowledgeGraphAgent do
  @moduledoc """
  Knowledge Graph Agent - Entity Extraction and Relationship Building
  =====================================================================

  The Knowledge Graph Agent builds a semantic network of entities and
  relationships from the user's documents.

  ## Capabilities

  1. **Entity Extraction**: Identify people, organizations, concepts
  2. **Relationship Detection**: Find connections between entities
  3. **Graph Building**: Construct and update the knowledge graph
  4. **Inference**: Discover implicit relationships
  5. **Query Support**: Provide graph-based context for queries

  ## Graph Structure

  ```
  ┌─────────────────────────────────────────────────────────────────────────┐
  │                        Knowledge Graph                                   │
  │                                                                          │
  │     ┌──────────┐                              ┌──────────┐              │
  │     │  Acme    │───── vendor_of ────────────►│ Project  │              │
  │     │  Corp    │                              │    X     │              │
  │     └──────────┘                              └──────────┘              │
  │          │                                          │                   │
  │          │                                          │                   │
  │     employs                                    managed_by               │
  │          │                                          │                   │
  │          ▼                                          ▼                   │
  │     ┌──────────┐                              ┌──────────┐              │
  │     │   John   │───── works_on ─────────────►│   Jane   │              │
  │     │   Smith  │                              │   Doe    │              │
  │     └──────────┘                              └──────────┘              │
  │                                                                          │
  │  Entity Types: Person, Organization, Project, Document, Concept         │
  │  Relationship Types: works_for, manages, related_to, mentions, etc.    │
  │                                                                          │
  └─────────────────────────────────────────────────────────────────────────┘
  ```

  ## Storage

  The graph is stored in:
  - PostgreSQL (nodes and edges tables)
  - CouchDB (entity details and metadata)
  - In-memory cache for fast traversal
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry
  alias Alem.AI.Claude

  @type user_id :: String.t()

  @entity_types ~w(person organization project document concept location event product)a
  @relationship_types ~w(works_for manages owns mentions related_to part_of created_by located_in)a

  defstruct [
    :user_id,
    :config,
    :graph_cache,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :knowledge_graph_agent))
  end

  @doc """
  Extract entities and relationships from text.
  """
  def extract_knowledge(user_id, document_id, text) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent),
      {:extract_knowledge, document_id, text}, 60_000)
  end

  @doc """
  Add an entity to the graph.
  """
  def add_entity(user_id, entity) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent), {:add_entity, entity})
  end

  @doc """
  Add a relationship between entities.
  """
  def add_relationship(user_id, source_id, target_id, relationship_type, metadata \\ %{}) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent),
      {:add_relationship, source_id, target_id, relationship_type, metadata})
  end

  @doc """
  Get entities related to a query.
  """
  def query_graph(user_id, query) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent), {:query_graph, query})
  end

  @doc """
  Get all entities of a specific type.
  """
  def get_entities(user_id, entity_type) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent), {:get_entities, entity_type})
  end

  @doc """
  Get relationships for an entity.
  """
  def get_relationships(user_id, entity_id) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent), {:get_relationships, entity_id})
  end

  @doc """
  Rebuild the entire graph.
  """
  def rebuild_graph(user_id) do
    GenServer.cast(Registry.lookup!(user_id, :knowledge_graph_agent), :rebuild_graph)
  end

  @doc """
  Get graph statistics.
  """
  def stats(user_id) do
    GenServer.call(Registry.lookup!(user_id, :knowledge_graph_agent), :stats)
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[KnowledgeGraphAgent:#{user_id}] Starting knowledge graph agent")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      graph_cache: %{
        entities: %{},
        relationships: []
      },
      stats: %{
        entity_count: 0,
        relationship_count: 0,
        documents_processed: 0
      }
    }

    # Load existing graph
    send(self(), :load_graph)

    {:ok, state}
  end

  @impl true
  def handle_info(:load_graph, state) do
    graph_cache = load_graph_from_storage(state.user_id)

    stats = %{state.stats |
      entity_count: map_size(graph_cache.entities),
      relationship_count: length(graph_cache.relationships)
    }

    {:noreply, %{state | graph_cache: graph_cache, stats: stats}}
  end

  @impl true
  def handle_call({:extract_knowledge, document_id, text}, _from, state) do
    case extract_entities_and_relationships(state, document_id, text) do
      {:ok, knowledge} ->
        # Update graph cache
        new_cache = merge_knowledge(state.graph_cache, knowledge)

        # Persist to storage
        persist_knowledge(state.user_id, knowledge)

        new_stats = %{state.stats |
          entity_count: map_size(new_cache.entities),
          relationship_count: length(new_cache.relationships),
          documents_processed: state.stats.documents_processed + 1
        }

        {:reply, {:ok, knowledge}, %{state | graph_cache: new_cache, stats: new_stats}}

      error ->
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:add_entity, entity}, _from, state) do
    entity_id = entity[:id] || generate_entity_id(entity)
    entity_with_id = Map.put(entity, :id, entity_id)

    new_entities = Map.put(state.graph_cache.entities, entity_id, entity_with_id)
    new_cache = %{state.graph_cache | entities: new_entities}

    # Persist
    persist_entity(state.user_id, entity_with_id)

    {:reply, {:ok, entity_id}, %{state | graph_cache: new_cache}}
  end

  @impl true
  def handle_call({:add_relationship, source_id, target_id, rel_type, metadata}, _from, state) do
    relationship = %{
      id: generate_relationship_id(),
      source_id: source_id,
      target_id: target_id,
      type: rel_type,
      metadata: metadata,
      created_at: DateTime.utc_now()
    }

    new_relationships = [relationship | state.graph_cache.relationships]
    new_cache = %{state.graph_cache | relationships: new_relationships}

    # Persist
    persist_relationship(state.user_id, relationship)

    {:reply, {:ok, relationship.id}, %{state | graph_cache: new_cache}}
  end

  @impl true
  def handle_call({:query_graph, query}, _from, state) do
    result = search_graph(state.graph_cache, query)
    {:reply, {:ok, result}, state}
  end

  @impl true
  def handle_call({:get_entities, entity_type}, _from, state) do
    entities = state.graph_cache.entities
    |> Map.values()
    |> Enum.filter(fn e -> e[:type] == entity_type end)

    {:reply, {:ok, entities}, state}
  end

  @impl true
  def handle_call({:get_relationships, entity_id}, _from, state) do
    relationships = state.graph_cache.relationships
    |> Enum.filter(fn r -> r.source_id == entity_id or r.target_id == entity_id end)

    {:reply, {:ok, relationships}, state}
  end

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, {:ok, state.stats}, state}
  end

  @impl true
  def handle_cast(:rebuild_graph, state) do
    Logger.info("[KnowledgeGraphAgent:#{state.user_id}] Rebuilding graph")

    # Queue rebuild job
    %{user_id: state.user_id, task: :rebuild_graph}
    |> Alem.Workers.GraphRebuild.new()
    |> Oban.insert()

    {:noreply, state}
  end

  # ===========================================================================
  # Knowledge Extraction
  # ===========================================================================

  defp extract_entities_and_relationships(state, document_id, text) do
    # Use LLM to extract entities and relationships
    prompt = build_extraction_prompt(text)

    case Claude.complete(prompt, %{
      model: state.config.ai.llm_model,
      max_tokens: 2000,
      temperature: 0.3
    }) do
      {:ok, response} ->
        parse_extraction_response(response, document_id)

      error -> error
    end
  end

  defp build_extraction_prompt(text) do
    """
    Extract entities and relationships from the following text.

    TEXT:
    #{String.slice(text, 0, 8000)}

    Return a JSON object with:
    1. "entities": Array of objects with {name, type, description}
       Types: person, organization, project, document, concept, location, event, product
    2. "relationships": Array of objects with {source, target, type, description}
       Types: works_for, manages, owns, mentions, related_to, part_of, created_by, located_in

    Be specific and extract all significant entities mentioned.

    JSON:
    """
  end

  defp parse_extraction_response(response, document_id) do
    # Extract JSON from response
    json_str = extract_json_from_response(response.content)

    case Jason.decode(json_str) do
      {:ok, %{"entities" => entities, "relationships" => relationships}} ->
        processed_entities = Enum.map(entities, fn e ->
          %{
            id: generate_entity_id(e),
            name: e["name"],
            type: String.to_atom(e["type"] || "concept"),
            description: e["description"],
            source_document: document_id,
            created_at: DateTime.utc_now()
          }
        end)

        processed_relationships = Enum.map(relationships, fn r ->
          %{
            id: generate_relationship_id(),
            source_name: r["source"],
            target_name: r["target"],
            type: String.to_atom(r["type"] || "related_to"),
            description: r["description"],
            source_document: document_id,
            created_at: DateTime.utc_now()
          }
        end)

        {:ok, %{entities: processed_entities, relationships: processed_relationships}}

      {:ok, _} ->
        {:ok, %{entities: [], relationships: []}}

      {:error, _} ->
        Logger.warn("[KnowledgeGraphAgent] Failed to parse extraction response")
        {:ok, %{entities: [], relationships: []}}
    end
  end

  defp extract_json_from_response(content) do
    # Try to find JSON in the response
    case Regex.run(~r/\{[\s\S]*\}/m, content) do
      [json] -> json
      nil -> "{}"
    end
  end

  # ===========================================================================
  # Graph Operations
  # ===========================================================================

  defp merge_knowledge(cache, knowledge) do
    new_entities = Enum.reduce(knowledge.entities, cache.entities, fn entity, acc ->
      Map.put(acc, entity.id, entity)
    end)

    new_relationships = knowledge.relationships ++ cache.relationships

    %{cache | entities: new_entities, relationships: new_relationships}
  end

  defp search_graph(cache, query) do
    query_lower = String.downcase(query)

    # Find matching entities
    matching_entities = cache.entities
    |> Map.values()
    |> Enum.filter(fn e ->
      String.contains?(String.downcase(e.name || ""), query_lower) or
      String.contains?(String.downcase(e.description || ""), query_lower)
    end)

    # Get relationships for matching entities
    entity_ids = Enum.map(matching_entities, & &1.id) |> MapSet.new()

    related_relationships = cache.relationships
    |> Enum.filter(fn r ->
      MapSet.member?(entity_ids, r.source_id) or MapSet.member?(entity_ids, r.target_id)
    end)

    %{
      entities: matching_entities,
      relationships: related_relationships,
      query: query
    }
  end

  # ===========================================================================
  # Persistence
  # ===========================================================================

  defp load_graph_from_storage(_user_id) do
    # TODO: Load from PostgreSQL/CouchDB
    %{entities: %{}, relationships: []}
  end

  defp persist_knowledge(user_id, knowledge) do
    Enum.each(knowledge.entities, fn e -> persist_entity(user_id, e) end)
    Enum.each(knowledge.relationships, fn r -> persist_relationship(user_id, r) end)
  end

  defp persist_entity(_user_id, _entity) do
    # TODO: Store in PostgreSQL and CouchDB
    :ok
  end

  defp persist_relationship(_user_id, _relationship) do
    # TODO: Store in PostgreSQL
    :ok
  end

  # ===========================================================================
  # Helpers
  # ===========================================================================

  defp generate_entity_id(entity) do
    name = entity[:name] || entity["name"] || ""
    type = entity[:type] || entity["type"] || "unknown"

    hash = :crypto.hash(:md5, "#{name}:#{type}") |> Base.url_encode64(padding: false)
    "ent_#{String.slice(hash, 0, 12)}"
  end

  defp generate_relationship_id do
    "rel_" <> (:crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false))
  end
end
