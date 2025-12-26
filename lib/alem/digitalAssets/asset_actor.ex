defmodule Alem.DigitalAssets.AssetActor do
  use GenServer, restart: :temporary

  @moduledoc """
  WHY: Each digital asset becomes an intelligent actor that can:
  - Understand its content and context
  - Transform based on domain requirements
  - Collaborate with AI agents for analysis
  - Learn from usage patterns
  """

  defstruct [
    :id,
    :asset_type,
    :content,
    :metadata,
    :domain_context,
    :capabilities,
    :ai_agents,
    :state,
    :learning_data
  ]

  # HOW: Start an asset actor for a specific digital asset
  def start_link(%{id: asset_id} = args) do
    GenServer.start_link(__MODULE__, args, name: via_tuple(asset_id))
  end

  defp via_tuple(asset_id) do
    {:via, Registry, {Alem.DigitalAssets.Registry, asset_id}}
  end

  # WHEN: Initialize asset actor with its capabilities
  def init(%{id: asset_id, asset_type: asset_type, domain_context: domain}) do
    asset = %__MODULE__{
      id: asset_id,
      asset_type: asset_type,
      domain_context: domain,
      capabilities: determine_capabilities(asset_type, domain),
      ai_agents: assign_ai_agents(asset_type, domain),
      state: :initializing,
      learning_data: %{usage_count: 0, transformations: [], performance_metrics: %{}}
    }

    # Load actual content
    {:ok, content} = load_asset_content(asset_id)
    asset = %{asset | content: content, state: :ready}

    # Schedule periodic optimization
    Process.send_after(self(), :optimize, 60_000)

    {:ok, asset}
  end

  # WHAT: Asset capabilities based on type and domain
  defp determine_capabilities("technical_drawing", "construction") do
    [:extract_dimensions, :material_takeoff, :code_compliance_check, :cost_estimation, :schedule_impact]
  end
  defp determine_capabilities("specification", "it_services") do
    [:requirement_extraction, :security_assessment, :compatibility_check, :license_analysis]
  end
  defp determine_capabilities("proposal", _domain) do
    [:content_analysis, :compliance_verification, :scoring, :comparison, :risk_assessment]
  end
  defp determine_capabilities("contract", _domain) do
    [:clause_extraction, :risk_analysis, :term_comparison, :compliance_monitoring]
  end
  defp determine_capabilities(_type, _domain) do
    [:content_analysis, :metadata_extraction, :search_indexing]
  end

  # WHO: Assign appropriate AI agents based on asset type and domain
  defp assign_ai_agents("technical_drawing", "construction") do
    ["ai_cad_analyzer", "ai_quantity_surveyor", "ai_code_compliance", "ai_cost_estimator"]
  end
  defp assign_ai_agents("specification", domain) do
    base_agents = ["ai_doc_intelligence", "ai_requirement_extractor"]
    domain_agents = case domain do
      "it_services" -> ["ai_security_analyzer", "ai_license_checker"]
      "construction" -> ["ai_building_code_checker", "ai_material_specifier"]
      "manufacturing" -> ["ai_quality_standards", "ai_process_analyzer"]
      _ -> []
    end
    base_agents ++ domain_agents
  end
  defp assign_ai_agents(_type, _domain) do
    ["ai_doc_intelligence", "ai_content_analyzer"]
  end

  # API Functions for Asset Transformation

  # WHAT: Transform asset content for specific use case
  def transform(asset_id, transformation_type, context \\ %{}) do
    GenServer.call(via_tuple(asset_id), {:transform, transformation_type, context})
  end

  # WHAT: Analyze asset with AI agents
  def analyze(asset_id, analysis_type, context \\ %{}) do
    GenServer.call(via_tuple(asset_id), {:analyze, analysis_type, context})
  end

  # WHAT: Extract specific data from asset
  def extract_data(asset_id, extraction_spec) do
    GenServer.call(via_tuple(asset_id), {:extract_data, extraction_spec})
  end

  # GenServer Callbacks

  # HOW: Handle transformation requests
  def handle_call({:transform, transformation_type, context}, _from, asset) do
    case perform_transformation(asset, transformation_type, context) do
      {:ok, result} ->
        # Update learning data
        updated_asset = update_learning_data(asset, :transformation, transformation_type, result)
        {:reply, {:ok, result}, updated_asset}

      {:error, reason} ->
        {:reply, {:error, reason}, asset}
    end
  end

  # HOW: Handle AI analysis requests
  def handle_call({:analyze, analysis_type, context}, _from, asset) do
    case perform_ai_analysis(asset, analysis_type, context) do
      {:ok, analysis_result} ->
        updated_asset = update_learning_data(asset, :analysis, analysis_type, analysis_result)
        {:reply, {:ok, analysis_result}, updated_asset}

      {:error, reason} ->
        {:reply, {:error, reason}, asset}
    end
  end

  # HOW: Handle data extraction requests
  def handle_call({:extract_data, extraction_spec}, _from, asset) do
    case perform_data_extraction(asset, extraction_spec) do
      {:ok, extracted_data} ->
        updated_asset = update_learning_data(asset, :extraction, extraction_spec, extracted_data)
        {:reply, {:ok, extracted_data}, updated_asset}

      {:error, reason} ->
        {:reply, {:error, reason}, asset}
    end
  end

  # WHEN: Periodic optimization
  def handle_info(:optimize, asset) do
    optimized_asset = optimize_asset_performance(asset)
    Process.send_after(self(), :optimize, 300_000)  # Next optimization in 5 minutes
    {:noreply, optimized_asset}
  end

  # Transformation Implementation

  # WHAT: Perform specific transformations based on asset type and capabilities
  defp perform_transformation(asset, "quantity_takeoff", context) when asset.asset_type == "technical_drawing" do
    if :material_takeoff in asset.capabilities do
      with {:ok, dimensions} <- extract_dimensions_from_drawing(asset.content),
           {:ok, materials} <- identify_materials(asset.content, context),
           {:ok, quantities} <- calculate_quantities(dimensions, materials) do

        result = %{
          type: "quantity_takeoff",
          dimensions: dimensions,
          materials: materials,
          quantities: quantities,
          confidence_score: calculate_confidence(quantities),
          generated_at: DateTime.utc_now()
        }

        {:ok, result}
      end
    else
      {:error, :capability_not_available}
    end
  end

  defp perform_transformation(asset, "compliance_matrix", context) when asset.asset_type == "specification" do
    if :requirement_extraction in asset.capabilities do
      with {:ok, requirements} <- extract_requirements(asset.content),
           {:ok, standards} <- get_applicable_standards(context.domain),
           {:ok, matrix} <- build_compliance_matrix(requirements, standards) do

        result = %{
          type: "compliance_matrix",
          requirements: requirements,
          standards: standards,
          compliance_matrix: matrix,
          compliance_score: calculate_compliance_score(matrix),
          generated_at: DateTime.utc_now()
        }

        {:ok, result}
      end
    else
      {:error, :capability_not_available}
    end
  end

  defp perform_transformation(_asset, transformation_type, _context) do
    {:error, "Transformation '#{transformation_type}' not supported"}
  end

  # AI Analysis Implementation

  # HOW: Coordinate with AI agents for analysis
  defp perform_ai_analysis(asset, analysis_type, context) do
    relevant_agents = filter_agents_for_analysis(asset.ai_agents, analysis_type)

    case relevant_agents do
      [] -> {:error, :no_suitable_agents}
      agents -> coordinate_ai_analysis(asset, agents, analysis_type, context)
    end
  end

  defp filter_agents_for_analysis(ai_agents, "cost_estimation") do
    Enum.filter(ai_agents, &String.contains?(&1, "cost"))
  end
  defp filter_agents_for_analysis(ai_agents, "compliance_check") do
    Enum.filter(ai_agents, &(String.contains?(&1, "compliance") or String.contains?(&1, "code")))
  end
  defp filter_agents_for_analysis(ai_agents, "risk_assessment") do
    Enum.filter(ai_agents, &String.contains?(&1, "risk"))
  end
  defp filter_agents_for_analysis(ai_agents, _analysis_type) do
    # Default to document intelligence agents
    Enum.filter(ai_agents, &String.contains?(&1, "doc_intelligence"))
  end

  # WHAT: Orchestrate multiple AI agents for comprehensive analysis
  defp coordinate_ai_analysis(asset, agents, analysis_type, context) do
    analysis_tasks = Enum.map(agents, fn agent_name ->
      Task.async(fn ->
        Alem.AI.AgentSupervisor.analyze(agent_name, asset.content, analysis_type, context)
      end)
    end)

    results = Task.await_many(analysis_tasks, 30_000)

    case aggregate_ai_results(results, analysis_type) do
      {:ok, aggregated} ->
        final_result = %{
          analysis_type: analysis_type,
          agents_used: agents,
          individual_results: results,
          aggregated_analysis: aggregated,
          confidence_score: calculate_ai_confidence(results),
          analyzed_at: DateTime.utc_now()
        }
        {:ok, final_result}

      {:error, reason} -> {:error, reason}
    end
  end

  # Helper Functions

  defp load_asset_content(asset_id) do
    # Implementation depends on storage system (S3, local, etc.)
    case Alem.Storage.get_content(asset_id) do
      {:ok, content} -> {:ok, content}
      {:error, _} -> {:error, :content_not_found}
    end
  end

  defp update_learning_data(asset, operation_type, operation_details, result) do
    updated_learning = %{
      asset.learning_data |
      usage_count: asset.learning_data.usage_count + 1,
      transformations: [
        %{type: operation_type, details: operation_details, timestamp: DateTime.utc_now()}
        | asset.learning_data.transformations
      ]
    }

    %{asset | learning_data: updated_learning}
  end

  defp optimize_asset_performance(asset) do
    # Analyze usage patterns and optimize capabilities
    case analyze_usage_patterns(asset.learning_data) do
      {:optimize_capabilities, new_capabilities} ->
        %{asset | capabilities: new_capabilities}

      {:cache_frequent_transformations, cache_data} ->
        # Implement caching for frequently used transformations
        asset

      :no_optimization_needed ->
        asset
    end
  end

  # Placeholder implementations for complex operations
  defp extract_dimensions_from_drawing(_content), do: {:ok, %{length: 100, width: 50, height: 30}}
  defp identify_materials(_content, _context), do: {:ok, ["concrete", "steel", "wood"]}
  defp calculate_quantities(_dimensions, _materials), do: {:ok, %{concrete: 50, steel: 10, wood: 25}}
  defp calculate_confidence(_quantities), do: 0.85
  defp extract_requirements(_content), do: {:ok, ["req1", "req2", "req3"]}
  defp get_applicable_standards(_domain), do: {:ok, ["ISO-9001", "ASTM-D1234"]}
  defp build_compliance_matrix(_requirements, _standards), do: {:ok, %{}}
  defp calculate_compliance_score(_matrix), do: 0.92
  defp aggregate_ai_results(results, _analysis_type), do: {:ok, %{summary: "analysis complete"}}
  defp calculate_ai_confidence(_results), do: 0.88
  defp analyze_usage_patterns(_learning_data), do: :no_optimization_needed
end
