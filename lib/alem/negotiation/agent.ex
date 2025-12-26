defmodule Alem.Negotiation.Agent do
  @moduledoc """
  AI-powered negotiation agent that provides analysis and recommendations.
  """

  alias Alem.AI.{Claude, Prompts}
  alias Alem.Negotiation
  alias Alem.Repo

  require Logger

  @doc """
  Analyze negotiation state and provide recommendations.
  """
  def analyze_and_recommend(negotiation_id) do
    negotiation = load_negotiation_context(negotiation_id)

    case analyze(negotiation) do
      {:ok, analysis} ->
        %{
          current_state: build_current_state(negotiation),
          recommended_actions: analysis["recommendations"] || [],
          deal_score: analysis["deal_score"],
          risk_alerts: analysis["risk_alerts"] || [],
          talking_points: analysis["talking_points"] || [],
          questions: analysis["questions_to_ask"] || []
        }

      {:error, reason} ->
        Logger.error("Negotiation analysis failed: #{inspect(reason)}")
        %{
          current_state: build_current_state(negotiation),
          recommended_actions: [],
          deal_score: nil,
          risk_alerts: [{:error, "Analysis unavailable"}],
          talking_points: [],
          questions: []
        }
    end
  end

  @doc """
  Draft a negotiation message using AI.
  """
  def draft_message(negotiation_id, message_type, opts \\ []) do
    negotiation = load_negotiation_context(negotiation_id)

    context = %{
      negotiation: negotiation_to_map(negotiation),
      message_type: message_type,
      additional_context: opts[:context],
      tone: opts[:tone] || "professional"
    }

    prompt = Prompts.draft_message_prompt(message_type, context)

    case Claude.complete(prompt, system: Prompts.negotiation_system()) do
      {:ok, response} ->
        parse_draft_response(response)

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Calculate deal score based on current position vs targets.
  """
  def calculate_deal_score(negotiation) do
    target = get_in(negotiation.target_position, ["total"]) || 0
    walk_away = get_in(negotiation.walk_away_position, ["total"]) || target * 1.5
    current = get_in(negotiation.current_position, ["total"]) || walk_away

    cond do
      current <= target -> 1.0
      current >= walk_away -> 0.0
      true ->
        range = walk_away - target
        position = current - target
        Float.round(1.0 - (position / range), 2)
    end
  end

  @doc """
  Get AI-suggested tactics based on negotiation state.
  """
  def suggest_tactics(negotiation_id) do
    negotiation = load_negotiation_context(negotiation_id)
    rounds = negotiation.rounds

    # Analyze patterns
    momentum = analyze_momentum(rounds)
    vendor_flexibility = estimate_vendor_flexibility(rounds)
    time_pressure = assess_time_pressure(negotiation)

    # Select appropriate tactics
    tactics = []
    |> add_tactic_if(momentum == "stalled", %{
      name: "Introduce New Variables",
      description: "Add new negotiation points to create movement",
      risk: "low"
    })
    |> add_tactic_if(vendor_flexibility == "high", %{
      name: "Push for Additional Concessions",
      description: "Vendor appears flexible, explore further reductions",
      risk: "medium"
    })
    |> add_tactic_if(time_pressure == "vendor", %{
      name: "Leverage Time Pressure",
      description: "Vendor may be motivated by fiscal deadlines",
      risk: "medium"
    })
    |> add_tactic_if(length(rounds) >= 3 && momentum == "positive", %{
      name: "Move to Close",
      description: "Good progress made, consider final offer",
      risk: "low"
    })

    tactics
  end

  # ============================================================================
  # Private Functions
  # ============================================================================

  defp load_negotiation_context(negotiation_id) do
    Negotiation.get!(negotiation_id)
    |> Repo.preload([
      :procurement,
      :vendor,
      :response,
      rounds: {from(r in Negotiation.Round, order_by: r.round_number), []},
      communications: {from(c in Negotiation.Communication, order_by: [desc: c.inserted_at]), []}
    ])
  end

  defp analyze(negotiation) do
    data = %{
      initial_position: negotiation.initial_position,
      current_position: negotiation.current_position,
      target_position: negotiation.target_position,
      walk_away_position: negotiation.walk_away_position,
      rounds: Enum.map(negotiation.rounds, &round_to_map/1),
      vendor_info: %{
        name: negotiation.vendor.organization.name,
        trust_tier: negotiation.vendor.trust_tier,
        trust_score: negotiation.vendor.trust_score
      },
      procurement_context: %{
        type: negotiation.procurement.procurement_type,
        categories: negotiation.procurement.categories,
        budget_range: %{
          min: negotiation.procurement.budget_min,
          max: negotiation.procurement.budget_max
        }
      }
    }

    prompt = Prompts.negotiation_analysis_prompt(data)

    case Claude.complete(prompt, system: Prompts.negotiation_system()) do
      {:ok, response} ->
        parse_analysis_response(response)

      {:error, _} = error ->
        error
    end
  end

  defp build_current_state(negotiation) do
    latest_round = List.first(negotiation.rounds)

    %{
      our_position: negotiation.current_position,
      vendor_position: latest_round && latest_round.vendor_position,
      gap: latest_round && latest_round.gap_value,
      gap_percent: latest_round && latest_round.gap_percent,
      rounds_completed: length(negotiation.rounds),
      momentum: latest_round && latest_round.momentum,
      deal_score: calculate_deal_score(negotiation)
    }
  end

  defp negotiation_to_map(negotiation) do
    %{
      id: negotiation.id,
      status: negotiation.status,
      initial_position: negotiation.initial_position,
      current_position: negotiation.current_position,
      target_position: negotiation.target_position,
      walk_away_position: negotiation.walk_away_position,
      rounds: Enum.map(negotiation.rounds, &round_to_map/1)
    }
  end

  defp round_to_map(round) do
    %{
      round_number: round.round_number,
      our_position: round.our_position,
      vendor_position: round.vendor_position,
      gap_value: round.gap_value,
      gap_percent: round.gap_percent,
      momentum: round.momentum,
      completed_at: round.completed_at
    }
  end

  defp parse_analysis_response(response) do
    text = get_text_content(response)

    case Jason.decode(text) do
      {:ok, analysis} -> {:ok, analysis}
      {:error, _} -> {:error, :invalid_response}
    end
  end

  defp parse_draft_response(response) do
    text = get_text_content(response)

    case Jason.decode(text) do
      {:ok, draft} ->
        {:ok, %{
          subject: draft["subject"],
          message: draft["message"],
          tone: draft["tone"],
          key_points: draft["key_points"],
          call_to_action: draft["call_to_action"]
        }}

      {:error, _} ->
        {:ok, %{message: text, subject: nil, tone: nil, key_points: [], call_to_action: nil}}
    end
  end

  defp get_text_content(response) do
    response.content
    |> Enum.find(%{}, &(&1["type"] == "text" || &1.type == :text))
    |> Map.get("text", Map.get(response, :text, ""))
  end

  defp analyze_momentum([]), do: "positive"
  defp analyze_momentum(rounds) when length(rounds) < 2, do: "positive"
  defp analyze_momentum(rounds) do
    [latest, previous | _] = rounds

    latest_gap = Decimal.to_float(latest.gap_value || Decimal.new(0))
    prev_gap = Decimal.to_float(previous.gap_value || Decimal.new(0))

    cond do
      latest_gap < prev_gap * 0.9 -> "positive"
      latest_gap > prev_gap * 1.1 -> "negative"
      true -> "stalled"
    end
  end

  defp estimate_vendor_flexibility(rounds) when length(rounds) < 2, do: "unknown"
  defp estimate_vendor_flexibility(rounds) do
    movements = rounds
    |> Enum.map(fn r ->
      get_in(r.vendor_movement, ["percent"]) || 0
    end)
    |> Enum.filter(&(&1 != 0))

    avg_movement = if Enum.empty?(movements), do: 0, else: Enum.sum(movements) / length(movements)

    cond do
      avg_movement > 5 -> "high"
      avg_movement > 2 -> "medium"
      true -> "low"
    end
  end

  defp assess_time_pressure(negotiation) do
    days_elapsed = if negotiation.started_at do
      DateTime.diff(DateTime.utc_now(), negotiation.started_at, :day)
    else
      0
    end

    target_date = negotiation.procurement.target_award_date

    cond do
      is_nil(target_date) -> "neutral"
      Date.diff(target_date, Date.utc_today()) < 7 -> "buyer"
      days_elapsed > 14 -> "vendor"
      true -> "neutral"
    end
  end

  defp add_tactic_if(tactics, true, tactic), do: [tactic | tactics]
  defp add_tactic_if(tactics, false, _tactic), do: tactics
end
