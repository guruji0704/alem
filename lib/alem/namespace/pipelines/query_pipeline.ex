defmodule Alem.Namespace.Pipelines.QueryPipeline do
  @moduledoc """
  Broadway pipeline for query processing.
  """

  use Broadway
  require Logger

  alias Alem.Namespace.AgentCoordinator

  @impl true
  def handle_message(:default, message, context) do
    user_id = context.user_id
    query_request = message.data

    Logger.debug("[QueryPipeline:#{user_id}] Processing query")

    # Process query through agent coordinator
    case AgentCoordinator.query(user_id, query_request.question, query_request.opts || []) do
      {:ok, response} ->
        # Send response back to caller if callback provided
        if query_request[:callback] do
          send(query_request.callback, {:query_response, query_request.id, response})
        end

        Broadway.Message.update_data(message, fn _ -> response end)

      {:error, reason} ->
        Broadway.Message.failed(message, reason)
    end
  end
end
