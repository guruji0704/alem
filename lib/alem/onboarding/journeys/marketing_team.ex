defmodule Alem.Onboarding.Journeys.MarketingTeam do
  @moduledoc """
  Internal marketing team onboarding journey.
  """

  def template do
    %{
      id: "marketing_team_journey_v1",
      name: "Marketing Team Onboarding",
      stakeholder_type: :marketing_team,
      estimated_duration_days: 14,
      phases: [
        content_strategy_phase(),
        campaign_management_phase(),
        analytics_phase()
      ],
      steps: build_all_steps()
    }
  end

  defp content_strategy_phase do
    %{
      id: "content_strategy",
      name: "Content Strategy",
      steps: [
        %{id: "brand_guidelines", name: "Brand Guidelines", type: :learning, estimated_time: "1 hour"},
        %{id: "content_calendar", name: "Content Calendar Setup", type: :setup, estimated_time: "2 hours"},
        %{id: "messaging_framework", name: "Messaging Framework", type: :learning, estimated_time: "1 hour"}
      ]
    }
  end

  defp campaign_management_phase do
    %{
      id: "campaign_management",
      name: "Campaign Management",
      steps: [
        %{id: "campaign_tools", name: "Campaign Tools Training", type: :training, estimated_time: "2 hours"},
        %{id: "lead_gen_workflows", name: "Lead Generation Workflows", type: :setup, estimated_time: "2 hours"},
        %{id: "first_campaign", name: "Launch First Campaign", type: :milestone, estimated_time: "4 hours"}
      ]
    }
  end

  defp analytics_phase do
    %{
      id: "analytics",
      name: "Analytics & Reporting",
      steps: [
        %{id: "analytics_dashboard", name: "Analytics Dashboard", type: :training, estimated_time: "1 hour"},
        %{id: "kpi_tracking", name: "KPI Tracking Setup", type: :setup, estimated_time: "1 hour"},
        %{id: "reporting_templates", name: "Reporting Templates", type: :setup, estimated_time: "1 hour"}
      ]
    }
  end

  defp build_all_steps do
    [content_strategy_phase(), campaign_management_phase(), analytics_phase()]
    |> Enum.flat_map(& &1.steps)
  end
end
