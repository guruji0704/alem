defmodule Alem.Onboarding.Journeys.SalesTeam do
  @moduledoc """
  Internal sales team onboarding journey.
  """

  def template do
    %{
      id: "sales_team_journey_v1",
      name: "Sales Team Onboarding",
      stakeholder_type: :sales_team,
      estimated_duration_days: 14,
      phases: [
        platform_mastery_phase(),
        sales_methodology_phase(),
        demo_proficiency_phase()
      ],
      steps: build_all_steps(),
      certifications: sales_certifications()
    }
  end

  defp platform_mastery_phase do
    %{
      id: "platform_mastery",
      name: "Platform Mastery",
      steps: [
        %{id: "product_deep_dive", name: "Product Deep Dive", type: :training, estimated_time: "2 hours"},
        %{id: "feature_exploration", name: "Feature Exploration", type: :hands_on, estimated_time: "3 hours"},
        %{id: "competitive_landscape", name: "Competitive Landscape", type: :learning, estimated_time: "1 hour"}
      ]
    }
  end

  defp sales_methodology_phase do
    %{
      id: "sales_methodology",
      name: "Sales Methodology",
      steps: [
        %{id: "buyer_personas", name: "Buyer Personas", type: :learning, estimated_time: "1 hour"},
        %{id: "objection_handling", name: "Objection Handling", type: :roleplay, estimated_time: "2 hours"},
        %{id: "value_proposition", name: "Value Proposition", type: :practice, estimated_time: "1 hour"}
      ]
    }
  end

  defp demo_proficiency_phase do
    %{
      id: "demo_proficiency",
      name: "Demo Proficiency",
      steps: [
        %{id: "demo_environment", name: "Demo Environment Setup", type: :setup, estimated_time: "30 minutes"},
        %{id: "demo_scripts", name: "Demo Scripts", type: :learning, estimated_time: "1 hour"},
        %{id: "practice_demos", name: "Practice Demos", type: :practice, estimated_time: "3 hours"},
        %{id: "certification_demo", name: "Certification Demo", type: :assessment, estimated_time: "1 hour"}
      ]
    }
  end

  defp build_all_steps do
    [platform_mastery_phase(), sales_methodology_phase(), demo_proficiency_phase()]
    |> Enum.flat_map(& &1.steps)
  end

  defp sales_certifications do
    %{
      platform_certified: %{required_score: 80, assessment: "platform_knowledge_test"},
      demo_certified: %{required_score: 85, assessment: "live_demo_evaluation"},
      sales_ready: %{prerequisites: [:platform_certified, :demo_certified]}
    }
  end
end
