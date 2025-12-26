defmodule Alem.Onboarding.Orchestrator do
  @moduledoc """
  Central onboarding orchestrator that manages personalized onboarding journeys
  for all stakeholder types in the alem.ai platform.

  ## Architecture Overview

  ```
  ┌─────────────────────────────────────────────────────────────────────────────┐
  │                      ONBOARDING ORCHESTRATOR                                 │
  │                                                                              │
  │  ┌─────────────────────────────────────────────────────────────────────────┐│
  │  │                    Journey Template Registry                             ││
  │  │                                                                          ││
  │  │  Sales Journey ─── Marketing Journey ─── Customer Journey               ││
  │  │        │                   │                     │                       ││
  │  │        └───────────┬───────┴─────────────────────┘                       ││
  │  │                    │                                                     ││
  │  │               Personalization Engine                                     ││
  │  │                    │                                                     ││
  │  │        ┌───────────┼───────────────────────┐                            ││
  │  │        ▼           ▼                       ▼                            ││
  │  │   Progress     AI Assistant          Automation                         ││
  │  │   Tracker       Integration           Engine                            ││
  │  │                                                                          ││
  │  └─────────────────────────────────────────────────────────────────────────┘│
  └─────────────────────────────────────────────────────────────────────────────┘
  ```

  ## Key Features

  1. **Multi-Stakeholder Support**: Different journey templates for each user type
  2. **AI-Powered Personalization**: Dynamic journey adaptation based on behavior
  3. **Real-time Progress Tracking**: PubSub-based progress updates
  4. **Automated Workflows**: Email sequences, reminders, escalations
  5. **Analytics & Insights**: Completion rates, time-to-productivity metrics
  """

  use GenServer
  require Logger

  alias Alem.Onboarding.{Journey, Step, Progress, Analytics, Automation}
  alias Alem.Actors.Identity
  alias Alem.Notifications.Engine, as: NotificationEngine

  # ============================================================================
  # State Structure
  # ============================================================================

  defstruct [
    :active_journeys,       # Map of user_id => Journey
    :journey_templates,     # Map of stakeholder_type => JourneyTemplate
    :progress_tracker,      # ETS table for progress tracking
    :automation_engine,     # Reference to automation engine
    :analytics_collector,   # Analytics aggregation state
    :notification_scheduler # Scheduled notification state
  ]

  # ============================================================================
  # PUBLIC API
  # ============================================================================

  @doc """
  Starts the Orchestrator GenServer.

  ## Options
  - `:name` - Process name (default: __MODULE__)
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Starts a new onboarding journey for a stakeholder.

  ## Parameters
  - `stakeholder_type`: One of :sales_team, :marketing_team, :customer_organization,
                        :vendor_organization, :employee
  - `user_info`: Map containing user details (%{id, email, name, role, ...})
  - `organization_context`: Optional org context for customization

  ## Returns
  - `{:ok, journey}` - Successfully started journey
  - `{:error, reason}` - Failed to start

  ## Example

      {:ok, journey} = Orchestrator.start_onboarding(
        :customer_organization,
        %{id: "user_123", email: "buyer@acme.com", name: "Jane Doe"},
        %{organization_id: "org_456", industry: "manufacturing"}
      )
  """
  def start_onboarding(stakeholder_type, user_info, organization_context \\ %{}) do
    onboarding_request = %{
      stakeholder_type: stakeholder_type,
      user_info: user_info,
      organization_context: organization_context,
      started_at: DateTime.utc_now(),
      personalization_data: gather_personalization_data(user_info, organization_context)
    }

    GenServer.call(__MODULE__, {:start_onboarding, onboarding_request})
  end

  @doc """
  Gets current onboarding progress for a user.

  Returns the full progress state including:
  - Current step
  - Completed steps
  - Upcoming steps
  - Overall completion percentage
  - AI recommendations for next actions
  """
  def get_onboarding_progress(user_id) do
    GenServer.call(__MODULE__, {:get_progress, user_id})
  end

  @doc """
  Marks a step as complete and advances the journey.

  ## Side Effects
  - Updates progress tracker
  - Triggers automation for next step
  - Broadcasts progress update via PubSub
  - Records analytics event
  """
  def complete_step(user_id, step_id, completion_data \\ %{}) do
    GenServer.call(__MODULE__, {:complete_step, user_id, step_id, completion_data})
  end

  @doc """
  Skips a step with a reason (for optional steps).
  """
  def skip_step(user_id, step_id, reason) do
    GenServer.call(__MODULE__, {:skip_step, user_id, step_id, reason})
  end

  @doc """
  Gets AI-powered recommendations for the current onboarding stage.
  """
  def get_ai_recommendations(user_id) do
    GenServer.call(__MODULE__, {:get_ai_recommendations, user_id})
  end

  @doc """
  Pauses an onboarding journey.
  """
  def pause_journey(user_id, reason \\ nil) do
    GenServer.call(__MODULE__, {:pause_journey, user_id, reason})
  end

  @doc """
  Resumes a paused journey.
  """
  def resume_journey(user_id) do
    GenServer.call(__MODULE__, {:resume_journey, user_id})
  end

  # ============================================================================
  # GENSERVER CALLBACKS
  # ============================================================================

  @impl true
  def init(opts) do
    # Initialize ETS table for fast progress lookups
    progress_table = :ets.new(:onboarding_progress, [:set, :protected])

    state = %__MODULE__{
      active_journeys: %{},
      journey_templates: load_journey_templates(),
      progress_tracker: progress_table,
      automation_engine: start_automation_engine(opts),
      analytics_collector: %{},
      notification_scheduler: %{}
    }

    Logger.info("[Onboarding.Orchestrator] Started with #{map_size(state.journey_templates)} journey templates")

    {:ok, state}
  end

  @impl true
  def handle_call({:start_onboarding, request}, _from, state) do
    case create_personalized_journey(request, state) do
      {:ok, journey} ->
        # Store the active journey
        new_active = Map.put(state.active_journeys, request.user_info.id, journey)

        # Store initial progress in ETS
        :ets.insert(state.progress_tracker, {request.user_info.id, initial_progress(journey)})

        # Schedule automated welcome sequence
        schedule_welcome_sequence(journey, state.automation_engine)

        # Broadcast journey started event
        broadcast_progress_update(request.user_info.id, :journey_started, journey)

        # Record analytics
        record_analytics_event(:journey_started, request)

        {:reply, {:ok, journey}, %{state | active_journeys: new_active}}

      {:error, reason} = error ->
        Logger.error("[Onboarding] Failed to start journey: #{inspect(reason)}")
        {:reply, error, state}
    end
  end

  @impl true
  def handle_call({:get_progress, user_id}, _from, state) do
    case :ets.lookup(state.progress_tracker, user_id) do
      [{^user_id, progress}] ->
        # Enrich with AI recommendations
        enriched_progress = enrich_progress_with_ai(progress, state)
        {:reply, {:ok, enriched_progress}, state}

      [] ->
        {:reply, {:error, :no_active_journey}, state}
    end
  end

  @impl true
  def handle_call({:complete_step, user_id, step_id, completion_data}, _from, state) do
    case :ets.lookup(state.progress_tracker, user_id) do
      [{^user_id, progress}] ->
        case advance_progress(progress, step_id, completion_data) do
          {:ok, new_progress} ->
            :ets.insert(state.progress_tracker, {user_id, new_progress})

            # Trigger next step automation
            trigger_next_step_automation(new_progress, state)

            # Broadcast update
            broadcast_progress_update(user_id, :step_completed, new_progress)

            # Check for milestone achievements
            check_and_award_milestones(user_id, new_progress)

            {:reply, {:ok, new_progress}, state}

          {:error, reason} ->
            {:reply, {:error, reason}, state}
        end

      [] ->
        {:reply, {:error, :no_active_journey}, state}
    end
  end

  @impl true
  def handle_call({:skip_step, user_id, step_id, reason}, _from, state) do
    case :ets.lookup(state.progress_tracker, user_id) do
      [{^user_id, progress}] ->
        new_progress = mark_step_skipped(progress, step_id, reason)
        :ets.insert(state.progress_tracker, {user_id, new_progress})

        # Record skip for analytics
        record_analytics_event(:step_skipped, %{user_id: user_id, step_id: step_id, reason: reason})

        {:reply, {:ok, new_progress}, state}

      [] ->
        {:reply, {:error, :no_active_journey}, state}
    end
  end

  @impl true
  def handle_call({:get_ai_recommendations, user_id}, _from, state) do
    case :ets.lookup(state.progress_tracker, user_id) do
      [{^user_id, progress}] ->
        recommendations = generate_ai_recommendations(progress, state)
        {:reply, {:ok, recommendations}, state}

      [] ->
        {:reply, {:error, :no_active_journey}, state}
    end
  end

  # ============================================================================
  # PRIVATE FUNCTIONS
  # ============================================================================

  defp load_journey_templates do
    %{
      sales_team: Alem.Onboarding.Journeys.SalesTeam.template(),
      marketing_team: Alem.Onboarding.Journeys.MarketingTeam.template(),
      customer_organization: Alem.Onboarding.Journeys.CustomerOrganization.template(),
      vendor_organization: Alem.Onboarding.Journeys.VendorOrganization.template(),
      employee: Alem.Onboarding.Journeys.Employee.template()
    }
  end

  defp create_personalized_journey(request, state) do
    template = Map.get(state.journey_templates, request.stakeholder_type)

    if template do
      personalized = Alem.Onboarding.Personalization.personalize_journey(
        template,
        request.user_info,
        request.organization_context,
        request.personalization_data
      )
      {:ok, personalized}
    else
      {:error, :unknown_stakeholder_type}
    end
  end

  defp initial_progress(journey) do
    %{
      journey_id: journey.id,
      current_step_index: 0,
      current_step: List.first(journey.steps),
      completed_steps: [],
      skipped_steps: [],
      started_at: DateTime.utc_now(),
      last_activity_at: DateTime.utc_now(),
      completion_percentage: 0,
      status: :in_progress
    }
  end

  defp advance_progress(progress, step_id, completion_data) do
    if progress.current_step.id == step_id do
      completed_step = %{
        progress.current_step |
        completed_at: DateTime.utc_now(),
        completion_data: completion_data
      }

      new_completed = [completed_step | progress.completed_steps]
      new_index = progress.current_step_index + 1

      # Calculate new completion percentage
      total_steps = length(progress.completed_steps) + length(progress.skipped_steps) +
                    1 + length(get_remaining_steps(progress))
      completion_pct = round((length(new_completed) / total_steps) * 100)

      {:ok, %{progress |
        current_step_index: new_index,
        current_step: get_next_step(progress),
        completed_steps: new_completed,
        last_activity_at: DateTime.utc_now(),
        completion_percentage: completion_pct,
        status: if(get_next_step(progress) == nil, do: :completed, else: :in_progress)
      }}
    else
      {:error, :step_mismatch}
    end
  end

  defp get_next_step(_progress) do
    # Implementation to get next step from journey
    nil
  end

  defp get_remaining_steps(_progress) do
    []
  end

  defp mark_step_skipped(progress, step_id, reason) do
    skipped = %{step_id: step_id, reason: reason, skipped_at: DateTime.utc_now()}
    %{progress | skipped_steps: [skipped | progress.skipped_steps]}
  end

  defp enrich_progress_with_ai(progress, _state) do
    # Add AI-generated insights and recommendations
    Map.put(progress, :ai_insights, %{
      recommended_next_action: "Complete the current step to unlock advanced features",
      estimated_completion_time: "15 minutes",
      personalized_tips: ["Tip 1", "Tip 2"]
    })
  end

  defp generate_ai_recommendations(progress, _state) do
    %{
      next_best_action: determine_next_best_action(progress),
      learning_resources: suggest_learning_resources(progress),
      peer_connections: suggest_peer_connections(progress),
      completion_strategies: suggest_completion_strategies(progress)
    }
  end

  defp determine_next_best_action(_progress), do: "Complete profile setup"
  defp suggest_learning_resources(_progress), do: []
  defp suggest_peer_connections(_progress), do: []
  defp suggest_completion_strategies(_progress), do: []

  defp gather_personalization_data(user_info, org_context) do
    %{
      user_role: user_info[:role],
      industry: org_context[:industry],
      organization_size: org_context[:size],
      experience_level: user_info[:experience_level]
    }
  end

  defp start_automation_engine(_opts) do
    # Start automation engine for scheduled tasks
    :automation_engine_ref
  end

  defp schedule_welcome_sequence(_journey, _engine) do
    # Schedule welcome emails and notifications
    :ok
  end

  defp trigger_next_step_automation(_progress, _state) do
    # Trigger automation for the next step
    :ok
  end

  defp broadcast_progress_update(user_id, event, data) do
    Phoenix.PubSub.broadcast(
      Alem.PubSub,
      "onboarding:#{user_id}",
      {event, data}
    )
  end

  defp record_analytics_event(_event_type, _data) do
    # Record event for analytics
    :ok
  end

  defp check_and_award_milestones(_user_id, _progress) do
    # Check for milestone achievements and award badges
    :ok
  end
end
