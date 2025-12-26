defmodule Alem.AI.Agent do
  use GenServer

  @moduledoc """
  WHY: AI agents provide specialized intelligence for procurement workflows
  WHAT: Each agent has domain expertise and can perform specific analyses
  HOW: Uses GenServer for stateful AI agent behavior and learning
  """

  defstruct [
    :id,
    :type,
    :capabilities,
    :model_config,
    :performance_metrics,
    :learning_data,
    :collaboration_history
  ]

  # HOW: Start an AI agent with specific configuration
  def start_link(%{type: agent_type, id: agent_id} = config) do
    GenServer.start_link(__MODULE__, config, name: via_tuple(agent_id))
  end

  defp via_tuple(agent_id) do
    {:via, Registry, {Alem.AI.AgentRegistry, agent_id}}
  end

  # WHEN: Initialize AI agent with capabilities and models
  def init(%{type: agent_type, id: agent_id, config: config}) do
    agent = %__MODULE__{
      id: agent_id,
      type: agent_type,
      capabilities: get_agent_capabilities(agent_type),
      model_config: get_model_config(agent_type, config),
      performance_metrics: %{accuracy: 0.85, speed: 1.2, confidence: 0.82},
      learning_data: %{analyses_performed: 0, feedback_received: []},
      collaboration_history: []
    }

    # Load pre-trained models or configurations
    {:ok, agent} = load_agent_models(agent)

    {:ok, agent}
  end

  # WHAT: Define capabilities for each agent type
  defp get_agent_capabilities("ai_cost_estimator") do
    [:material_cost_analysis, :labor_estimation, :overhead_calculation, :risk_adjustment, :market_pricing]
  end
  defp get_agent_capabilities("ai_compliance_checker") do
    [:regulation_verification, :standard_compliance, :risk_identification, :audit_trail, :documentation_review]
  end
  defp get_agent_capabilities("ai_technical_analyzer") do
    [:specification_analysis, :technical_feasibility, :performance_assessment, :compatibility_check, :optimization_suggestions]
  end
  defp get_agent_capabilities("ai_doc_intelligence") do
    [:content_extraction, :classification, :summarization, :key_data_identification, :relationship_mapping]
  end
  defp get_agent_capabilities(_agent_type) do
    [:general_analysis, :content_processing, :pattern_recognition]
  end

  # API Functions

  # WHAT: Perform analysis using AI agent capabilities
  def analyze(agent_pid, content, analysis_type, context) do
    GenServer.call(agent_pid, {:analyze, content, analysis_type, context}, 30_000)
  end

  # WHAT: Provide feedback to improve agent performance
  def provide_feedback(agent_pid, analysis_id, feedback) do
    GenServer.cast(agent_pid, {:feedback, analysis_id, feedback})
  end

  # WHAT: Get agent performance metrics
  def get_metrics(agent_pid) do
    GenServer.call(agent_pid, :get_metrics)
  end

  # GenServer Callbacks

  # HOW: Handle analysis requests
  def handle_call({:analyze, content, analysis_type, context}, _from, agent) do
    case perform_analysis(agent, content, analysis_type, context) do
      {:ok, result} ->
        # Update performance metrics and learning data
        updated_agent = update_agent_learning(agent, analysis_type, result)
        analysis_id = generate_analysis_id()

        full_result = Map.put(result, :analysis_id, analysis_id)
        {:reply, {:ok, full_result}, updated_agent}

      {:error, reason} ->
        {:reply, {:error, reason}, agent}
    end
  end

  def handle_call(:get_metrics, _from, agent) do
    {:reply, agent.performance_metrics, agent}
  end

  # WHEN: Handle feedback for continuous learning
  def handle_cast({:feedback, analysis_id, feedback}, agent) do
    updated_learning = %{
      agent.learning_data |
      feedback_received: [
        %{analysis_id: analysis_id, feedback: feedback, timestamp: DateTime.utc_now()}
        | agent.learning_data.feedback_received
      ]
    }

    # Adjust performance metrics based on feedback
    updated_metrics = adjust_metrics_from_feedback(agent.performance_metrics, feedback)

    updated_agent = %{agent |
      learning_data: updated_learning,
      performance_metrics: updated_metrics
    }

    {:noreply, updated_agent}
  end

  # Analysis Implementation

  # HOW: Perform domain-specific analysis
  defp perform_analysis(%{type: "ai_cost_estimator"} = agent, content, "cost_estimation", context) do
    if :material_cost_analysis in agent.capabilities do
      with {:ok, materials} <- extract_materials_from_content(content),
           {:ok, quantities} <- extract_quantities_from_content(content),
           {:ok, market_prices} <- get_market_prices(materials, context),
           {:ok, labor_costs} <- estimate_labor_costs(content, context),
           {:ok, overhead} <- calculate_overhead(context) do

        total_cost = calculate_total_cost(materials, quantities, market_prices, labor_costs, overhead)
        risk_adjustment = calculate_risk_adjustment(context)

        result = %{
          agent_type: agent.type,
          analysis_type: "cost_estimation",
          materials: materials,
          quantities: quantities,
          material_costs: calculate_material_costs(materials, quantities, market_prices),
          labor_costs: labor_costs,
          overhead: overhead,
          subtotal: total_cost,
          risk_adjustment: risk_adjustment,
          total_estimated_cost: total_cost * (1 + risk_adjustment),
          confidence_score: agent.performance_metrics.confidence,
          breakdown: build_cost_breakdown(materials, quantities, market_prices, labor_costs, overhead),
          recommendations: generate_cost_recommendations(total_cost, context),
          analyzed_at: DateTime.utc_now()
        }

        {:ok, result}
      end
    else
      {:error, :capability_not_available}
    end
  end

  defp perform_analysis(%{type: "ai_compliance_checker"} = agent, content, "compliance_check", context) do
    if :regulation_verification in agent.capabilities do
      with {:ok, requirements} <- extract_requirements_from_content(content),
           {:ok, applicable_regulations} <- get_applicable_regulations(context),
           {:ok, compliance_matrix} <- check_compliance(requirements, applicable_regulations),
           {:ok, risk_areas} <- identify_risk_areas(compliance_matrix) do

        result = %{
          agent_type: agent.type,
          analysis_type: "compliance_check",
          requirements: requirements,
          applicable_regulations: applicable_regulations,
          compliance_matrix: compliance_matrix,
          compliance_score: calculate_overall_compliance_score(compliance_matrix),
          risk_areas: risk_areas,
          recommendations: generate_compliance_recommendations(risk_areas),
          audit_trail: create_audit_trail(requirements, applicable_regulations),
          confidence_score: agent.performance_metrics.confidence,
          analyzed_at: DateTime.utc_now()
        }

        {:ok, result}
      end
    else
      {:error, :capability_not_available}
    end
  end

  defp perform_analysis(%{type: "ai_technical_analyzer"} = agent, content, "technical_assessment", context) do
    if :specification_analysis in agent.capabilities do
      with {:ok, specifications} <- parse_technical_specifications(content),
           {:ok, feasibility} <- assess_technical_feasibility(specifications, context),
           {:ok, performance} <- evaluate_performance_metrics(specifications),
           {:ok, compatibility} <- check_system_compatibility(specifications, context) do

        result = %{
          agent_type: agent.type,
          analysis_type: "technical_assessment",
          specifications: specifications,
          feasibility_assessment: feasibility,
          performance_metrics: performance,
          compatibility_analysis: compatibility,
          technical_score: calculate_technical_score(feasibility, performance, compatibility),
          risks: identify_technical_risks(specifications, feasibility),
          recommendations: generate_technical_recommendations(specifications, performance),
          optimization_suggestions: suggest_optimizations(specifications, context),
          confidence_score: agent.performance_metrics.confidence,
          analyzed_at: DateTime.utc_now()
        }

        {:ok, result}
      end
    else
      {:error, :capability_not_available}
    end
  end

  defp perform_analysis(_agent, _content, analysis_type, _context) do
    {:error, "Analysis type '#{analysis_type}' not supported by this agent"}
  end

  # Helper Functions

  defp get_model_config(agent_type, config) do
    base_config = %{
      "ai_cost_estimator" => %{model: "cost_estimation_v2", precision: :high},
      "ai_compliance_checker" => %{model: "compliance_v1", regulation_db: "latest"},
      "ai_technical_analyzer" => %{model: "technical_analysis_v3", domain_knowledge: :comprehensive}
    }

    Map.merge(base_config[agent_type] || %{}, config)
  end

  defp load_agent_models(agent) do
    # Load pre-trained models, knowledge bases, etc.
    # This would integrate with your ML infrastructure
    {:ok, agent}
  end

  defp update_agent_learning(agent, analysis_type, result) do
    updated_learning = %{
      agent.learning_data |
      analyses_performed: agent.learning_data.analyses_performed + 1
    }

    %{agent | learning_data: updated_learning}
  end

  defp adjust_metrics_from_feedback(metrics, %{accuracy: feedback_accuracy}) when is_number(feedback_accuracy) do
    # Exponential moving average for metrics adjustment
    alpha = 0.1
    new_accuracy = metrics.accuracy * (1 - alpha) + feedback_accuracy * alpha
    %{metrics | accuracy: new_accuracy}
  end
  defp adjust_metrics_from_feedback(metrics, _feedback), do: metrics

  defp generate_analysis_id do
    "analysis_#{System.unique_integer([:positive])}_#{DateTime.utc_now() |> DateTime.to_unix()}"
  end

  # Placeholder implementations for complex AI operations
  defp extract_materials_from_content(_content), do: {:ok, ["steel", "concrete", "aluminum"]}
  defp extract_quantities_from_content(_content), do: {:ok, %{"steel" => 100, "concrete" => 50, "aluminum" => 25}}
  defp get_market_prices(_materials, _context), do: {:ok, %{"steel" => 1.5, "concrete" => 0.8, "aluminum" => 2.1}}
  defp estimate_labor_costs(_content, _context), do: {:ok, 5000}
  defp calculate_overhead(_context), do: {:ok, 1500}
  defp calculate_total_cost(_materials, _quantities, _prices, labor, overhead), do: labor + overhead + 2500
  defp calculate_risk_adjustment(_context), do: 0.15
  defp calculate_material_costs(_materials, _quantities, _prices), do: 2500
  defp build_cost_breakdown(_materials, _quantities, _prices, _labor, _overhead), do: %{}
  defp generate_cost_recommendations(_total, _context), do: ["Consider bulk purchasing", "Negotiate labor rates"]

  defp extract_requirements_from_content(_content), do: {:ok, ["req1", "req2", "req3"]}
  defp get_applicable_regulations(_context), do: {:ok, ["ISO-9001", "SOX", "GDPR"]}
  defp check_compliance(_requirements, _regulations), do: {:ok, %{}}
  defp identify_risk_areas(_matrix), do: {:ok, ["data_privacy", "financial_reporting"]}
  defp calculate_overall_compliance_score(_matrix), do: 0.87
  defp generate_compliance_recommendations(_risks), do: ["Implement data encryption", "Enhance audit controls"]
  defp create_audit_trail(_req, _reg), do: %{created_at: DateTime.utc_now(), verified_by: "ai_agent"}

  defp parse_technical_specifications(_content), do: {:ok, %{cpu: "8 cores", memory: "32GB", storage: "1TB SSD"}}
  defp assess_technical_feasibility(_specs, _context), do: {:ok, %{feasible: true, confidence: 0.9}}
  defp evaluate_performance_metrics(_specs), do: {:ok, %{score: 85, benchmarks: %{}}}
  defp check_system_compatibility(_specs, _context), do: {:ok, %{compatible: true, issues: []}}
  defp calculate_technical_score(_feasibility, _performance, _compatibility), do: 88
  defp identify_technical_risks(_specs, _feasibility), do: ["performance_bottleneck", "integration_complexity"]
  defp generate_technical_recommendations(_specs, _performance), do: ["Increase memory to 64GB", "Consider SSD upgrade"]
  defp suggest_optimizations(_specs, _context), do: ["Use containerization", "Implement caching layer"]
end
