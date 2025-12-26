defmodule Alem.Onboarding.Journeys.Employee do
  @moduledoc """
  General employee onboarding journey.
  """

  def template do
    %{
      id: "employee_journey_v1",
      name: "Employee Onboarding",
      stakeholder_type: :employee,
      estimated_duration_days: 30,
      phases: [
        company_culture_phase(),
        role_training_phase(),
        tools_access_phase()
      ],
      steps: build_all_steps()
    }
  end

  defp company_culture_phase do
    %{
      id: "company_culture",
      name: "Company Culture",
      steps: [
        %{id: "welcome_session", name: "Welcome Session", type: :meeting, estimated_time: "1 hour"},
        %{id: "values_training", name: "Company Values", type: :learning, estimated_time: "30 minutes"},
        %{id: "team_introductions", name: "Team Introductions", type: :social, estimated_time: "2 hours"}
      ]
    }
  end

  defp role_training_phase do
    %{
      id: "role_training",
      name: "Role-Specific Training",
      steps: [
        %{id: "role_overview", name: "Role Overview", type: :learning, estimated_time: "1 hour"},
        %{id: "process_training", name: "Process Training", type: :training, estimated_time: "4 hours"},
        %{id: "mentor_assignment", name: "Mentor Assignment", type: :social, estimated_time: "30 minutes"}
      ]
    }
  end

  defp tools_access_phase do
    %{
      id: "tools_access",
      name: "Tools & System Access",
      steps: [
        %{id: "system_access", name: "System Access Setup", type: :setup, estimated_time: "1 hour"},
        %{id: "tool_training", name: "Tool Training", type: :training, estimated_time: "2 hours"},
        %{id: "security_training", name: "Security Training", type: :compliance, estimated_time: "1 hour"}
      ]
    }
  end

  defp build_all_steps do
    [company_culture_phase(), role_training_phase(), tools_access_phase()]
    |> Enum.flat_map(& &1.steps)
  end
end
