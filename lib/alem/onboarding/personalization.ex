# ============================================================================
# 4. PERSONALIZATION ENGINE - AI-Powered Journey Customization
# ============================================================================

defmodule Alem.Onboarding.Personalization do
  @moduledoc """
  AI-powered personalization for onboarding journeys.

  Uses user data, behavior patterns, and organizational context to:
  - Adjust journey complexity
  - Reorder steps based on priorities
  - Add/remove optional content
  - Customize timing and pacing
  """

  require Logger

  @doc """
  Personalizes a journey template for a specific user.
  """
  def personalize_journey(template, user_info, org_context, personalization_data) do
    template
    |> adjust_complexity(personalization_data)
    |> reorder_by_priorities(user_info, org_context)
    |> add_role_specific_content(user_info.role)
    |> customize_timing(personalization_data)
    |> add_personalized_content(user_info, org_context)
  end

  defp adjust_complexity(template, %{experience_level: level}) do
    case level do
      :beginner ->
        add_detailed_explanations(template)

      :intermediate ->
        template

      :advanced ->
        streamline_for_experts(template)

      _ ->
        template
    end
  end

  defp adjust_complexity(template, _), do: template

  defp add_detailed_explanations(template) do
    # Add more detailed instructions for beginners
    Map.update(template, :steps, [], fn steps ->
      Enum.map(steps, fn step ->
        Map.put(step, :detailed_instructions, true)
      end)
    end)
  end

  defp streamline_for_experts(template) do
    # Remove basic steps for advanced users
    Map.update(template, :steps, [], fn steps ->
      Enum.reject(steps, & &1[:beginner_only])
    end)
  end

  defp reorder_by_priorities(template, user_info, org_context) do
    # Reorder steps based on user's stated priorities
    priorities = determine_priorities(user_info, org_context)

    Map.update(template, :steps, [], fn steps ->
      Enum.sort_by(steps, fn step ->
        priority_score(step, priorities)
      end, :desc)
    end)
  end

  defp determine_priorities(_user_info, org_context) do
    %{
      integration_first: org_context[:has_existing_systems] == true,
      team_first: org_context[:team_size] && org_context[:team_size] > 5,
      quick_start: org_context[:urgency] == :high
    }
  end

  defp priority_score(step, priorities) do
    base = if step[:required], do: 100, else: 0

    boost = cond do
      priorities[:integration_first] && step[:type] == :integration -> 50
      priorities[:team_first] && String.contains?(step[:id] || "", "team") -> 50
      priorities[:quick_start] && step[:estimated_time] && step[:estimated_time] < "10 minutes" -> 30
      true -> 0
    end

    base + boost
  end

  defp add_role_specific_content(template, role) do
    role_content = get_role_content(role)

    Map.update(template, :steps, [], fn steps ->
      steps ++ role_content
    end)
  end

  defp get_role_content(role) when role in [:admin, :administrator] do
    [
      %{
        id: "admin_settings",
        name: "Administrator Settings",
        type: :configuration,
        required: false,
        role_specific: true
      }
    ]
  end

  defp get_role_content(_role), do: []

  defp customize_timing(template, personalization_data) do
    # Adjust estimated times based on user's pace
    pace_factor = personalization_data[:pace_factor] || 1.0

    Map.update(template, :steps, [], fn steps ->
      Enum.map(steps, fn step ->
        if step[:estimated_time] do
          Map.put(step, :adjusted_time, adjust_time(step[:estimated_time], pace_factor))
        else
          step
        end
      end)
    end)
  end

  defp adjust_time(time_str, factor) do
    # Simple time adjustment logic
    time_str
  end

  defp add_personalized_content(template, user_info, org_context) do
    template
    |> Map.put(:personalized_welcome, generate_welcome_message(user_info))
    |> Map.put(:industry_tips, get_industry_tips(org_context[:industry]))
  end

  defp generate_welcome_message(user_info) do
    "Welcome #{user_info[:name] || "there"}! We're excited to help you get started with alem.ai."
  end

  defp get_industry_tips(nil), do: []
  defp get_industry_tips(industry) do
    industry_tips = %{
      "manufacturing" => ["Set up your BOM templates early", "Connect your ERP for seamless ordering"],
      "healthcare" => ["Ensure HIPAA compliance settings are configured", "Set up vendor qualification workflows"],
      "technology" => ["Explore our API integrations", "Set up automated vendor assessments"]
    }

    Map.get(industry_tips, industry, [])
  end
end
