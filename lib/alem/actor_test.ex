defmodule Alem.ActorTest do
  use ExUnit.Case, async: true
  use Alem.DataCase

  @moduledoc """
  WHY: Ensure actor authentication, authorization, and collaboration work correctly
  WHAT: Test all actor interactions, AI agent behaviors, and real-time features
  HOW: Use ExUnit with custom helpers for actor scenarios
  """

  alias Alem.Actors.Identity
  alias Alem.Authorization.PolicyEngine
  alias Alem.DigitalAssets.AssetActor
  alias Alem.AI.AgentSupervisor

  describe "Actor Authentication & Authorization" do
    # WHO: Test different actor types and their permissions
    test "procurement specialist can create RFP" do
      # GIVEN: A procurement specialist actor
      specialist = insert(:actor_identity, %{
        actor_type: :human,
        role: "procurement_specialist",
        capabilities: ["create_rfp", "evaluate_proposals"],
        permissions: %{"rfp" => ["create", "read", "update"]}
      })

      # WHEN: Trying to create an RFP
      result = PolicyEngine.authorize(specialist, :create, "rfp", %{})

      # THEN: Authorization should succeed
      assert {:ok, %{permission: :granted}} = result
    end

    test "AI agent can act on behalf of paired human" do
      # GIVEN: A human actor and paired AI agent
      human = insert(:actor_identity, %{
        actor_type: :human,
        role: "technical_evaluator",
        capabilities: ["technical_assessment"]
      })

      ai_agent = insert(:actor_identity, %{
        actor_type: :ai_agent,
        role: "ai_technical_analysis",
        ai_pairing_id: human.id,
        capabilities: ["auto_score", "compliance_verify"]
      })

      # WHEN: AI agent tries to perform technical evaluation on behalf of human
      result = PolicyEngine.authorize(ai_agent, :technical_evaluate, "proposal", %{
        on_behalf_of: human.id
      })

      # THEN: Authorization should succeed with delegation
      assert {:ok, %{permission: :granted, delegation: true}} = result
    end

    test "unauthorized actor cannot access restricted resources" do
      # GIVEN: A vendor actor
      vendor = insert(:actor_identity, %{
        actor_type: :human,
        role: "vendor_account_mgr",
        capabilities: ["submit_proposals"]
      })

      # WHEN: Trying to access internal evaluation data
      result = PolicyEngine.authorize(vendor, :read, "evaluation_data", %{})

      # THEN: Authorization should fail
      assert {:error, :action_not_allowed} = result
    end
  end

  describe "Digital Asset Actor System" do
    # WHAT: Test intelligent asset processing capabilities
    test "technical drawing asset performs quantity takeoff" do
      # GIVEN: A technical drawing asset
      asset_id = "drawing_001"
      {:ok, _pid} = AssetActor.start_link(%{
        id: asset_id,
        asset_type: "technical_drawing",
        domain_context: "construction"
      })

      # WHEN: Requesting quantity takeoff transformation
      result = AssetActor.transform(asset_id, "quantity_takeoff", %{project_type: "residential"})

      # THEN: Should return detailed quantities
      assert {:ok, %{
        type: "quantity_takeoff",
        quantities: quantities,
        confidence_score: confidence
      }} = result

      assert is_map(quantities)
      assert confidence > 0.8
    end

    test "specification asset generates compliance matrix" do
      # GIVEN: A specification document asset
      asset_id = "spec_001"
      {:ok, _pid} = AssetActor.start_link(%{
        id: asset_id,
        asset_type: "specification",
        domain_context: "it_services"
      })

      # WHEN: Requesting compliance matrix transformation
      result = AssetActor.transform(asset_id, "compliance_matrix", %{domain: "cybersecurity"})

      # THEN: Should return compliance analysis
      assert {:ok, %{
        type: "compliance_matrix",
        compliance_score: score,
        compliance_matrix: matrix
      }} = result

      assert score >= 0.0 and score <= 1.0
      assert is_map(matrix)
    end
  end

  describe "AI Agent Intelligence" do
    # HOW: Test AI agent analysis capabilities
    test "cost estimation agent provides detailed analysis" do
      # GIVEN: A cost estimation AI agent
      {:ok, agent_pid} = AgentSupervisor.start_agent("ai_cost_estimator")

      # WHEN: Requesting cost analysis
      content = "50 cubic yards of concrete, 10 tons of steel rebar, 40 hours labor"
      result = Alem.AI.Agent.analyze(agent_pid, content, "cost_estimation", %{
        location: "downtown",
        project_size: "medium"
      })

      # THEN: Should return detailed cost breakdown
      assert {:ok, %{
        analysis_type: "cost_estimation",
        total_estimated_cost: total_cost,
        material_costs: material_costs,
        labor_costs: labor_costs,
        confidence_score: confidence
      }} = result

      assert is_number(total_cost) and total_cost > 0
      assert is_map(material_costs)
      assert is_number(labor_costs)
      assert confidence > 0.7
    end

    test "compliance checker identifies regulatory issues" do
      # GIVEN: A compliance checking AI agent
      {:ok, agent_pid} = AgentSupervisor.start_agent("ai_compliance_checker")

      # WHEN: Checking compliance for a specification
      content = "Software must store customer data in US servers only"
      result = Alem.AI.Agent.analyze(agent_pid, content, "compliance_check", %{
        regulations: ["GDPR", "SOX", "HIPAA"],
        industry: "healthcare"
      })

      # THEN: Should identify compliance status and risks
      assert {:ok, %{
        analysis_type: "compliance_check",
        compliance_score: score,
        risk_areas: risks,
        recommendations: recommendations
      }} = result

      assert is_number(score) and score >= 0.0 and score <= 1.0
      assert is_list(risks)
      assert is_list(recommendations)
    end
  end

  describe "Real-time Collaboration" do
    # WHEN: Test real-time actor coordination
    test "multiple actors can collaborate on RFP evaluation" do
      # GIVEN: Multiple actors working on same RFP
      procurement_specialist = insert(:actor_identity, role: "procurement_specialist")
      technical_evaluator = insert(:actor_identity, role: "technical_evaluator")
      finance_manager = insert(:actor_identity, role: "finance_manager")

      rfp = insert(:rfp)

      # WHEN: All actors join collaboration session
      {:ok, proc_view, _html} = live(conn_for_actor(procurement_specialist), ~p"/rfp/#{rfp.id}/collaborate")
      {:ok, tech_view, _html} = live(conn_for_actor(technical_evaluator), ~p"/rfp/#{rfp.id}/collaborate")
      {:ok, finance_view, _html} = live(conn_for_actor(finance_manager), ~p"/rfp/#{rfp.id}/collaborate")

      # THEN: All actors should see each other as active
      assert render(proc_view) =~ technical_evaluator.name
      assert render(tech_view) =~ procurement_specialist.name
      assert render(finance_view) =~ "3 active collaborators"
    end

    test "AI agent insights are shared with all collaborators" do
      # GIVEN: Collaboration session with AI agent active
      specialist = insert(:actor_identity, role: "procurement_specialist")
      {:ok, view, _html} = live(conn_for_actor(specialist), ~p"/rfp/123/collaborate")

      # Activate AI agent
      view |> element("#activate-ai-cost-estimator") |> render_click()

      # WHEN: AI agent generates insight
      Phoenix.PubSub.broadcast(Alem.PubSub, "rfp:123",
        {:ai_insight, "ai_cost_estimator", %{
          type: "cost_optimization",
          message: "Consider bulk purchasing to reduce costs by 15%",
          confidence: 0.89
        }})

      # THEN: Insight should appear in UI
      assert render(view) =~ "Consider bulk purchasing"
      assert render(view) =~ "89% confidence"
    end
  end

  describe "Integration Testing" do
    # WHERE: Test full workflow integration
    test "complete RFP evaluation workflow with human-AI collaboration" do
      # GIVEN: RFP with technical specification document
      rfp = insert(:rfp)
      spec_asset = insert(:digital_asset, %{
        rfp_id: rfp.id,
        asset_type: "specification",
        content: "Server requirements: 32GB RAM, 8 CPU cores, 1TB SSD"
      })

      specialist = insert(:actor_identity, role: "procurement_specialist")
      tech_evaluator = insert(:actor_identity, role: "technical_evaluator")

      # WHEN: Starting evaluation workflow
      {:ok, proc_view, _html} = live(conn_for_actor(specialist), ~p"/rfp/#{rfp.id}/collaborate")

      # Activate AI technical analyzer
      proc_view |> element("#activate-ai-technical-analyzer") |> render_click()

      # Request asset analysis
      proc_view
      |> element("#analyze-asset-#{spec_asset.id}")
      |> render_click(%{"analysis_type" => "technical_assessment"})

      # Technical evaluator joins and reviews AI analysis
      {:ok, tech_view, _html} = live(conn_for_actor(tech_evaluator), ~p"/rfp/#{rfp.id}/collaborate")

      # Wait for AI analysis to complete
      assert_receive {:asset_analysis_complete, _, "technical_assessment", result}

      # THEN: Analysis should be comprehensive and accurate
      assert result.analysis_type == "technical_assessment"
      assert result.technical_score > 0
      assert length(result.recommendations) > 0

      # Both actors should see the results
      assert render(proc_view) =~ "Technical analysis complete"
      assert render(tech_view) =~ "Technical score:"
    end
  end

  # Test Helpers

  defp conn_for_actor(actor) do
    build_conn()
    |> init_test_session(%{"current_actor" => actor})
    |> Plug.Test.put_req_header("accept", "text/html")
  end

  defp insert(factory, attrs \\ %{}) do
    # Factory implementation for creating test data
    case factory do
      :actor_identity ->
        %Identity{}
        |> Identity.changeset(Map.merge(%{
          actor_type: :human,
          role: "test_role",
          email: "test@example.com",
          name: "Test Actor",
          tenant_id: Ecto.UUID.generate(),
          capabilities: []
        }, attrs))
        |> Alem.Repo.insert!()

      :rfp ->
        # Create test RFP
        %{id: Ecto.UUID.generate(), title: "Test RFP", status: :active}

      :digital_asset ->
        # Create test digital asset
        Map.merge(%{
          id: Ecto.UUID.generate(),
          asset_type: "document",
          content: "test content"
        }, attrs)
    end
  end
end
