# ============================================================================
# 5. AUTOMATION ENGINE - Scheduled Tasks and Workflows
# ============================================================================

defmodule Alem.Onboarding.Automation do
  @moduledoc """
  Automation engine for onboarding workflows.

  Handles:
  - Welcome email sequences
  - Progress check-ins
  - Inactivity reminders
  - Milestone celebrations
  - Manager notifications
  """

  use GenServer
  require Logger

  alias Alem.Notifications.Engine, as: NotificationEngine

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Schedules the welcome sequence for a new user.
  """
  def schedule_welcome_sequence(journey) do
    GenServer.cast(__MODULE__, {:schedule_welcome, journey})
  end

  @doc """
  Schedules a check-in reminder.
  """
  def schedule_checkin(user_id, delay) do
    GenServer.cast(__MODULE__, {:schedule_checkin, user_id, delay})
  end

  @doc """
  Triggers an inactivity reminder.
  """
  def trigger_inactivity_reminder(user_id) do
    GenServer.cast(__MODULE__, {:inactivity_reminder, user_id})
  end

  @impl true
  def init(_opts) do
    # Initialize with empty scheduled tasks
    {:ok, %{scheduled_tasks: %{}}}
  end

  @impl true
  def handle_cast({:schedule_welcome, journey}, state) do
    user_id = journey.user_info.id

    # Schedule immediate welcome email
    send_welcome_email(journey)

    # Schedule day 1 follow-up
    Process.send_after(self(), {:send_day1_followup, user_id}, :timer.hours(24))

    # Schedule day 3 check-in
    Process.send_after(self(), {:send_checkin, user_id}, :timer.hours(72))

    {:noreply, state}
  end

  @impl true
  def handle_cast({:schedule_checkin, user_id, delay}, state) do
    Process.send_after(self(), {:send_checkin, user_id}, delay)
    {:noreply, state}
  end

  @impl true
  def handle_cast({:inactivity_reminder, user_id}, state) do
    send_inactivity_reminder(user_id)
    {:noreply, state}
  end

  @impl true
  def handle_info({:send_welcome, user_id}, state) do
    Logger.info("[Onboarding.Automation] Sending welcome to #{user_id}")
    # Send welcome notification
    {:noreply, state}
  end

  @impl true
  def handle_info({:send_day1_followup, user_id}, state) do
    Logger.info("[Onboarding.Automation] Sending day 1 follow-up to #{user_id}")
    send_day1_followup_email(user_id)
    {:noreply, state}
  end

  @impl true
  def handle_info({:send_checkin, user_id}, state) do
    Logger.info("[Onboarding.Automation] Sending check-in to #{user_id}")
    send_checkin_email(user_id)
    {:noreply, state}
  end

  # ============================================================================
  # EMAIL TEMPLATES
  # ============================================================================

  defp send_welcome_email(journey) do
    NotificationEngine.send(%{
      type: :email,
      template: :onboarding_welcome,
      recipient: journey.user_info.email,
      data: %{
        name: journey.user_info.name,
        stakeholder_type: journey.stakeholder_type,
        first_step: List.first(journey.steps)
      }
    })
  end

  defp send_day1_followup_email(user_id) do
    case Alem.Onboarding.Orchestrator.get_onboarding_progress(user_id) do
      {:ok, progress} ->
        NotificationEngine.send(%{
          type: :email,
          template: :onboarding_day1_followup,
          recipient_id: user_id,
          data: %{
            completion_percentage: progress.completion_percentage,
            current_step: progress.current_step
          }
        })

      _ ->
        :ok
    end
  end

  defp send_checkin_email(user_id) do
    case Alem.Onboarding.Orchestrator.get_onboarding_progress(user_id) do
      {:ok, progress} ->
        NotificationEngine.send(%{
          type: :email,
          template: :onboarding_checkin,
          recipient_id: user_id,
          data: %{
            completion_percentage: progress.completion_percentage,
            days_since_start: days_since(progress.started_at),
            recommendations: get_recommendations(progress)
          }
        })

      _ ->
        :ok
    end
  end

  defp send_inactivity_reminder(user_id) do
    NotificationEngine.send(%{
      type: :email,
      template: :onboarding_inactivity_reminder,
      recipient_id: user_id,
      data: %{
        message: "We noticed you haven't visited in a while. Need any help?"
      }
    })
  end

  defp days_since(datetime) do
    DateTime.diff(DateTime.utc_now(), datetime, :day)
  end

  defp get_recommendations(progress) do
    case Alem.Onboarding.Orchestrator.get_ai_recommendations(progress.user_id) do
      {:ok, recs} -> recs
      _ -> []
    end
  end
end
