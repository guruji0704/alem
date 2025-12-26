# ===========================================================================
# Broadway Pipeline Implementations
# ===========================================================================

defmodule Alem.Namespace.Pipelines.Producer do
  @moduledoc """
  GenStage Producer for namespace pipelines.
  Accepts push messages and emits them to Broadway.
  """

  use GenStage

  def start_link(opts) do
    name = Keyword.fetch!(opts, :name)
    GenStage.start_link(__MODULE__, opts, name: name)
  end

  def push(producer, message) do
    GenStage.cast(producer, {:push, message})
  end

  @impl true
  def init(_opts) do
    {:producer, %{queue: :queue.new(), demand: 0}}
  end

  @impl true
  def handle_cast({:push, message}, state) do
    new_queue = :queue.in(message, state.queue)
    dispatch_events(%{state | queue: new_queue})
  end

  @impl true
  def handle_demand(demand, state) when demand > 0 do
    dispatch_events(%{state | demand: state.demand + demand})
  end

  defp dispatch_events(state) do
    {events, new_queue, new_demand} = take_events(state.queue, state.demand, [])
    {:noreply, events, %{state | queue: new_queue, demand: new_demand}}
  end

  defp take_events(queue, 0, events), do: {Enum.reverse(events), queue, 0}
  defp take_events(queue, demand, events) do
    case :queue.out(queue) do
      {{:value, event}, new_queue} ->
        take_events(new_queue, demand - 1, [event | events])
      {:empty, queue} ->
        {Enum.reverse(events), queue, demand}
    end
  end
end
