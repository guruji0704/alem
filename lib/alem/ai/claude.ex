defmodule Alem.AI.Claude do
  @moduledoc """
  Claude API client for AI-powered features.
  """

  require Logger

  @behaviour Alem.AI.ClaudeBehaviour

  @base_url "https://api.anthropic.com/v1"
  @default_model "claude-sonnet-4-20250514"
  @default_max_tokens 4096

  # ============================================================================
  # Public API
  # ============================================================================

  @doc """
  Send a completion request to Claude.
  """
  @impl true
  def complete(prompt, opts \\ []) when is_binary(prompt) do
    messages = [%{role: "user", content: prompt}]
    complete_messages(messages, opts)
  end

  @doc """
  Send a multi-turn conversation to Claude.
  """
  @impl true
  def complete_messages(messages, opts \\ []) when is_list(messages) do
    model = opts[:model] || @default_model
    max_tokens = opts[:max_tokens] || @default_max_tokens
    temperature = opts[:temperature] || 0.7
    system_prompt = opts[:system]

    body = %{
      model: model,
      max_tokens: max_tokens,
      temperature: temperature,
      messages: messages
    }

    body = if system_prompt, do: Map.put(body, :system, system_prompt), else: body

    case make_request("/messages", body) do
      {:ok, response} ->
        emit_telemetry(:completion, response)
        {:ok, parse_response(response)}

      {:error, error} ->
        Logger.error("Claude API error: #{inspect(error)}")
        {:error, error}
    end
  end

  @doc """
  Send a request with tool use.
  """
  @impl true
  def tool_use(prompt, tools, opts \\ []) when is_binary(prompt) and is_list(tools) do
    model = opts[:model] || @default_model
    max_tokens = opts[:max_tokens] || @default_max_tokens
    system_prompt = opts[:system]

    body = %{
      model: model,
      max_tokens: max_tokens,
      messages: [%{role: "user", content: prompt}],
      tools: tools
    }

    body = if system_prompt, do: Map.put(body, :system, system_prompt), else: body

    case make_request("/messages", body) do
      {:ok, response} ->
        emit_telemetry(:tool_use, response)
        {:ok, parse_response(response)}

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Stream a completion response.
  """
  @impl true
  def stream(prompt, callback, opts \\ []) when is_binary(prompt) and is_function(callback, 1) do
    model = opts[:model] || @default_model
    max_tokens = opts[:max_tokens] || @default_max_tokens
    system_prompt = opts[:system]

    body = %{
      model: model,
      max_tokens: max_tokens,
      messages: [%{role: "user", content: prompt}],
      stream: true
    }

    body = if system_prompt, do: Map.put(body, :system, system_prompt), else: body

    stream_request("/messages", body, callback)
  end

  # ============================================================================
  # Private Functions
  # ============================================================================

  defp make_request(endpoint, body) do
    url = @base_url <> endpoint

    headers = [
      {"content-type", "application/json"},
      {"x-api-key", api_key()},
      {"anthropic-version", "2023-06-01"}
    ]

    case Req.post(url, json: body, headers: headers, receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        {:ok, response_body}

      {:ok, %{status: status, body: response_body}} ->
        {:error, %{status: status, body: response_body}}

      {:error, error} ->
        {:error, error}
    end
  end

  defp stream_request(endpoint, body, callback) do
    url = @base_url <> endpoint

    headers = [
      {"content-type", "application/json"},
      {"x-api-key", api_key()},
      {"anthropic-version", "2023-06-01"}
    ]

    Task.start(fn ->
      Req.post(url,
        json: body,
        headers: headers,
        into: fn {:data, chunk}, acc ->
          case parse_sse_chunk(chunk) do
            {:event, event_data} ->
              callback.(event_data)
            :skip ->
              :ok
          end
          {:cont, acc}
        end
      )
    end)
  end

  defp parse_sse_chunk(chunk) do
    case String.split(chunk, "data: ", parts: 2) do
      [_, json_str] ->
        json_str = String.trim(json_str)
        if json_str != "[DONE]" do
          case Jason.decode(json_str) do
            {:ok, data} -> {:event, data}
            _ -> :skip
          end
        else
          :skip
        end
      _ ->
        :skip
    end
  end

  defp parse_response(response) do
    %{
      id: response["id"],
      model: response["model"],
      content: response["content"],
      stop_reason: response["stop_reason"],
      usage: response["usage"]
    }
  end

  defp api_key do
    Application.get_env(:alem, :anthropic_api_key) ||
      System.get_env("ANTHROPIC_API_KEY") ||
      raise "ANTHROPIC_API_KEY not configured"
  end

  defp emit_telemetry(operation, response) do
    usage = response["usage"] || %{}

    :telemetry.execute(
      [:alem, :ai, :claude, operation],
      %{
        input_tokens: usage["input_tokens"] || 0,
        output_tokens: usage["output_tokens"] || 0
      },
      %{model: response["model"]}
    )
  end
end
