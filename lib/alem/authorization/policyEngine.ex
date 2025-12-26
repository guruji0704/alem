defmodule Alem.Authorization.PolicyEngine do
  @moduledoc """
  WHY: Implements fine-grained authorization for human-AI actor collaboration
  WHAT: Evaluates permissions based on actor, resource, action, and context
  """

  alias Alem.Actors.Identity

  # WHAT: Core authorization decision point
  def authorize(actor, action, resource, context \\ %{}) do
    with {:ok, actor_identity} <- get_actor_identity(actor),
         {:ok, policy} <- get_policy(actor_identity.role, resource),
         {:ok, permission} <- evaluate_permission(policy, action, context) do
      {:ok, permission}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  # WHO: Retrieves actor identity with caching for performance
  defp get_actor_identity(%{id: actor_id}) do
    case Alem.Cache.get("actor_identity:#{actor_id}") do
      nil ->
        case Alem.Repo.get(Identity, actor_id) do
          nil -> {:error, :actor_not_found}
          identity ->
            Alem.Cache.put("actor_identity:#{actor_id}", identity, ttl: 300)
            {:ok, identity}
        end
      cached_identity -> {:ok, cached_identity}
    end
  end

  # WHAT: Role-based policy definitions
  defp get_policy(role, resource) do
    policies = %{
      "procurement_specialist" => %{
        "rfp" => [:create, :read, :update, :evaluate],
        "vendor" => [:read, :communicate, :evaluate],
        "proposal" => [:read, :evaluate, :score],
        "contract" => [:read, :negotiate]
      },
      "technical_evaluator" => %{
        "rfp" => [:read, :add_technical_requirements],
        "proposal" => [:read, :technical_evaluate, :compliance_check],
        "vendor" => [:read, :technical_assess],
        "specification" => [:create, :read, :update, :validate]
      },
      "finance_manager" => %{
        "budget" => [:read, :approve, :allocate],
        "proposal" => [:read, :financial_evaluate],
        "contract" => [:read, :approve, :payment_authorize],
        "invoice" => [:read, :approve, :process]
      },
      "ai_procurement_assistant" => %{
        "rfp" => [:draft, :suggest_improvements, :auto_populate],
        "document" => [:generate, :template_apply, :format],
        "communication" => [:draft, :schedule, :track],
        "process" => [:automate, :monitor, :optimize]
      },
      "ai_technical_analysis" => %{
        "proposal" => [:auto_score, :compliance_verify, :analyze],
        "specification" => [:parse, :validate, :suggest_improvements],
        "requirement" => [:extract, :classify, :trace],
        "standard" => [:check_compliance, :suggest_alternatives]
      }
    }

    case get_in(policies, [role, resource]) do
      nil -> {:error, :policy_not_found}
      actions -> {:ok, %{allowed_actions: actions, role: role, resource: resource}}
    end
  end

  # WHEN: Context-aware permission evaluation
  defp evaluate_permission(policy, action, context) do
    cond do
      action in policy.allowed_actions ->
        evaluate_context_conditions(policy, action, context)

      # AI agents can act on behalf of paired humans
      is_ai_acting_for_human?(policy.role, context) ->
        evaluate_delegation_permission(policy, action, context)

      true ->
        {:error, :action_not_allowed}
    end
  end

  # HOW: AI agents inherit permissions from their human pairs
  defp is_ai_acting_for_human?(ai_role, %{on_behalf_of: human_actor_id}) when ai_role |> String.starts_with?("ai_") do
    case get_actor_identity(%{id: human_actor_id}) do
      {:ok, human_identity} ->
        ai_role_base = String.replace_prefix(ai_role, "ai_", "")
        String.contains?(human_identity.role, ai_role_base)
      _ -> false
    end
  end
  defp is_ai_acting_for_human?(_, _), do: false

  defp evaluate_delegation_permission(policy, action, %{on_behalf_of: human_actor_id} = context) do
    with {:ok, human_identity} <- get_actor_identity(%{id: human_actor_id}),
         {:ok, human_policy} <- get_policy(human_identity.role, policy.resource),
         {:ok, _} <- evaluate_permission(human_policy, action, Map.drop(context, [:on_behalf_of])) do
      {:ok, %{permission: :granted, delegation: true, human_actor: human_actor_id}}
    end
  end

  # WHEN: Additional context-based conditions
  defp evaluate_context_conditions(policy, action, context) do
    case check_time_based_access(action, context) do
      {:ok, _} -> check_resource_ownership(policy, action, context)
      error -> error
    end
  end

  defp check_time_based_access(action, %{procurement_phase: phase}) when action in [:approve, :award] do
    if phase in [:evaluation_complete, :negotiation_complete] do
      {:ok, :time_condition_met}
    else
      {:error, :premature_action}
    end
  end
  defp check_time_based_access(_, _), do: {:ok, :no_time_restriction}

  defp check_resource_ownership(policy, action, %{resource_id: resource_id, actor_id: actor_id}) do
    # Example: Check if actor is assigned to this procurement
    case Alem.Procurement.actor_assigned_to_resource?(actor_id, resource_id) do
      true -> {:ok, %{permission: :granted, conditions_met: true}}
      false -> {:error, :not_assigned_to_resource}
    end
  end
  defp check_resource_ownership(_, _, _), do: {:ok, %{permission: :granted}}
end
