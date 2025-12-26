defmodule Alem.AI.AgentSupervisor do
  use DynamicSupervisor

  @moduledoc """
  WHY: Manages lifecycle of AI agents and coordinates their interactions
  WHAT: Spawns, monitors, and coordinates AI agents based on demand
  HOW: Uses DynamicSupervisor pattern for scalable agent management
  """

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  # WHO: Creates AI agents on demand
  def start_agent(agent_type, config \\ %{}) do
    child_spec = {
      Alem.AI.Agent,
      %{type: agent_type, config: config, id: generate_agent_id(agent_type)}
    }

    DynamicSupervisor.start_child(__MODULE__, child_spec)
  end

  # WHAT: Route analysis requests to appropriate agents
  def analyze(agent_name, content, analysis_type, context) do
    case get_or_create_agent(agent_name) do
      {:ok, agent_pid} ->
        Alem.AI.Agent.analyze(agent_pid, content, analysis_type, context)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp get_or_create_agent(agent_name) do
    case Registry.lookup(Alem.AI.AgentRegistry, agent_name) do
      [{pid, _}] -> {:ok, pid}
      [] -> start_agent(agent_name)
    end
  end

  defp generate_agent_id(agent_type) do
    "#{agent_type}_#{System.unique_integer([:positive])}"
  end
end
