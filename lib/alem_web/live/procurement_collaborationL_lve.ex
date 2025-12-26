defmodule AlemWeb.ProcurementCollaborationLive do
  use AlemWeb, :live_view

  @moduledoc """
  WHY: Enable real-time collaboration between human and AI actors
  WHAT: LiveView interface for procurement workflow with actor coordination
  HOW: Uses Phoenix PubSub for real-time updates and actor state management
  """

  alias Alem.Actors.Identity
  alias Alem.Authorization.PolicyEngine
  alias Alem.DigitalAssets.AssetActor
  alias Alem.AI.AgentSupervisor

  # WHEN: Mount the LiveView with actor authentication
  def mount(%{"rfp_id" => rfp_id}, %{"current_actor" => current_actor}, socket) do
    # WHO: Verify actor has access to this RFP
    case PolicyEngine.authorize(current_actor, :read, "rfp", %{resource_id: rfp_id}) do
      {:ok, _permission} ->
        # WHAT: Initialize socket state with actor context
        socket =
          socket
          |> assign(:current_actor, current_actor)
          |> assign(:rfp_id, rfp_id)
          |> assign(:active_actors, [])
          |> assign(:ai_agents, [])
          |> assign(:collaboration_state, :initializing)
          |> assign(:digital_assets, [])
          |> assign(:ai_insights, [])
          |> assign(:loading, true)

        # WHERE: Subscribe to real-time updates for this RFP
        Phoenix.PubSub.subscribe(Alem.PubSub, "rfp:#{rfp_id}")
        Phoenix.PubSub.subscribe(Alem.PubSub, "actor_collaboration:#{current_actor.id}")

        # WHEN: Load initial data asynchronously
        send(self(), :load_initial_data)

        {:ok, socket}

      {:error, _reason} ->
        {:ok, redirect(socket, to: "/unauthorized")}
    end
  end

  # HOW: Load initial collaboration data
  def handle_info(:load_initial_data, socket) do
    rfp_id = socket.assigns.rfp_id
    current_actor = socket.assigns.current_actor

    # Load RFP data and associated actors
    with {:ok, rfp} <- Alem.Procurement.get_rfp(rfp_id),
         {:ok, active_actors} <- get_active_actors_for_rfp(rfp_id),
         {:ok, ai_agents} <- get_paired_ai_agents(current_actor),
         {:ok, digital_assets} <- get_rfp_digital_assets(rfp_id) do

      socket =
        socket
        |> assign(:rfp, rfp)
        |> assign(:active_actors, active_actors)
        |> assign(:ai_agents, ai_agents)
        |> assign(:digital_assets, digital_assets)
        |> assign(:collaboration_state, :active)
        |> assign(:loading, false)

      # Announce actor presence
      broadcast_actor_presence(rfp_id, current_actor, :joined)

      {:noreply, socket}
    else
      {:error, _reason} ->
        socket =
          socket
          |> put_flash(:error, "Failed to load collaboration data")
          |> assign(:loading, false)

        {:noreply, socket}
    end
  end

  # WHAT: Handle actor presence updates
  def handle_info({:actor_presence, actor, status}, socket) do
    updated_actors = case status do
      :joined -> [actor | socket.assigns.active_actors] |> Enum.uniq_by(& &1.id)
      :left -> Enum.reject(socket.assigns.active_actors, &(&1.id == actor.id))
    end

    socket = assign(socket, :active_actors, updated_actors)
    {:noreply, socket}
  end

  # WHEN: Handle AI agent insights
  def handle_info({:ai_insight, agent_type, insight}, socket) do
    new_insight = %{
      agent_type: agent_type,
      insight: insight,
      timestamp: DateTime.utc_now(),
      id: System.unique_integer([:positive])
    }

    updated_insights = [new_insight | socket.assigns.ai_insights] |> Enum.take(10)
    socket = assign(socket, :ai_insights, updated_insights)

    {:noreply, socket}
  end

  # HOW: Handle digital asset analysis requests
  def handle_event("analyze_asset", %{"asset_id" => asset_id, "analysis_type" => analysis_type}, socket) do
    current_actor = socket.assigns.current_actor

    # WHO: Check if actor can perform this analysis
    case PolicyEngine.authorize(current_actor, :analyze, "digital_asset", %{resource_id: asset_id}) do
      {:ok, _permission} ->
        # WHAT: Start async analysis
        Task.start(fn ->
          case AssetActor.analyze(asset_id, analysis_type, %{actor_id: current_actor.id}) do
            {:ok, result} ->
              # Broadcast results to all collaborators
              Phoenix.PubSub.broadcast(Alem.PubSub, "rfp:#{socket.assigns.rfp_id}",
                {:asset_analysis_complete, asset_id, analysis_type, result})

            {:error, reason} ->
              Phoenix.PubSub.broadcast(Alem.PubSub, "rfp:#{socket.assigns.rfp_id}",
                {:asset_analysis_failed, asset_id, analysis_type, reason})
          end
        end)

        socket = put_flash(socket, :info, "Analysis started for #{analysis_type}")
        {:noreply, socket}

      {:error, _reason} ->
        socket = put_flash(socket, :error, "You don't have permission to perform this analysis")
        {:noreply, socket}
    end
  end

  # WHAT: Handle AI agent activation requests
  def handle_event("activate_ai_agent", %{"agent_type" => agent_type, "context" => context}, socket) do
    current_actor = socket.assigns.current_actor

    case PolicyEngine.authorize(current_actor, :activate_ai, "ai_agent", %{agent_type: agent_type}) do
      {:ok, _permission} ->
        # HOW: Start AI agent for this collaboration session
        case AgentSupervisor.start_agent(agent_type, %{
          collaboration_context: %{
            rfp_id: socket.assigns.rfp_id,
            human_actor: current_actor,
            session_id: socket.id
          }
        }) do
          {:ok, agent_pid} ->
            # Subscribe to agent insights
            Phoenix.PubSub.subscribe(Alem.PubSub, "ai_agent:#{agent_type}:#{socket.assigns.rfp_id}")

            updated_agents = [%{type: agent_type, pid: agent_pid, status: :active} | socket.assigns.ai_agents]
            socket = assign(socket, :ai_agents, updated_agents)

            socket = put_flash(socket, :info, "AI Agent #{agent_type} activated")
            {:noreply, socket}

          {:error, reason} ->
            socket = put_flash(socket, :error, "Failed to activate AI agent: #{reason}")
            {:noreply, socket}
        end

      {:error, _reason} ->
        socket = put_flash(socket, :error, "You don't have permission to activate this AI agent")
        {:noreply, socket}
    end
  end

  # WHEN: Handle collaborative decision making
  def handle_event("make_decision", %{"decision_type" => decision_type, "decision_data" => decision_data}, socket) do
    current_actor = socket.assigns.current_actor
    rfp_id = socket.assigns.rfp_id

    case PolicyEngine.authorize(current_actor, :make_decision, decision_type, %{
      resource_id: rfp_id,
      decision_data: decision_data
    }) do
      {:ok, _permission} ->
        # WHAT: Record and broadcast decision
        decision = %{
          type: decision_type,
          data: decision_data,
          made_by: current_actor,
          rfp_id: rfp_id,
          timestamp: DateTime.utc_now()
        }

        case Alem.Decisions.record_decision(decision) do
          {:ok, recorded_decision} ->
            # Broadcast to all collaborators
            Phoenix.PubSub.broadcast(Alem.PubSub, "rfp:#{rfp_id}",
              {:decision_made, recorded_decision})

            socket = put_flash(socket, :info, "Decision recorded successfully")
            {:noreply, socket}

          {:error, reason} ->
            socket = put_flash(socket, :error, "Failed to record decision: #{reason}")
            {:noreply, socket}
        end

      {:error, reason} ->
        socket = put_flash(socket, :error, "Decision not authorized: #{reason}")
        {:noreply, socket}
    end
  end

  # Helper Functions

  defp get_active_actors_for_rfp(rfp_id) do
    # Query actors currently working on this RFP
    {:ok, []}  # Placeholder
  end

  defp get_paired_ai_agents(current_actor) do
    # Get AI agents paired with this human actor
    {:ok, []}  # Placeholder
  end

  defp get_rfp_digital_assets(rfp_id) do
    # Get digital assets associated with this RFP
    {:ok, []}  # Placeholder
  end

  defp broadcast_actor_presence(rfp_id, actor, status) do
    Phoenix.PubSub.broadcast(Alem.PubSub, "rfp:#{rfp_id}", {:actor_presence, actor, status})
  end
end
