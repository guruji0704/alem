defmodule Alem.Namespace.Agents.IngestionAgent do
  @moduledoc """
  Ingestion Agent - Document Parsing and Extraction
  ==================================================

  The Ingestion Agent handles:
  1. Document type detection
  2. Text extraction from various formats
  3. Metadata extraction
  4. Content normalization
  5. Language detection

  ## Supported Formats

  - PDF (via pdf-extract or pdftotext)
  - DOCX (via docx library)
  - XLSX/CSV (via xlsxir/nimble_csv)
  - HTML (via Floki)
  - Plain text
  - Markdown
  - JSON/YAML

  ## Extraction Pipeline

  ```
  Raw File
      │
      ▼
  ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
  │   Detect     │ ──► │   Extract    │ ──► │   Normalize  │
  │   Type       │     │   Content    │     │   & Enrich   │
  └──────────────┘     └──────────────┘     └──────────────┘
       │                     │                     │
  MIME type             Raw text             Clean text
  detection             extraction           + metadata
  ```
  """

  use GenServer
  require Logger

  alias Alem.Namespace.Registry

  @type user_id :: String.t()

  defstruct [
    :user_id,
    :config,
    :stats
  ]

  # ===========================================================================
  # Client API
  # ===========================================================================

  def start(user_id, config) do
    GenServer.start_link(__MODULE__, {user_id, config}, name: Registry.via(user_id, :ingestion_agent))
  end

  @doc """
  Extract content from a document.
  """
  def extract(user_id, document) do
    GenServer.call(Registry.lookup!(user_id, :ingestion_agent), {:extract, document}, 60_000)
  end

  @doc """
  Detect document type.
  """
  def detect_type(user_id, filename, content) do
    GenServer.call(Registry.lookup!(user_id, :ingestion_agent), {:detect_type, filename, content})
  end

  # ===========================================================================
  # GenServer Implementation
  # ===========================================================================

  @impl true
  def init({user_id, config}) do
    Logger.info("[IngestionAgent:#{user_id}] Starting ingestion agent")

    state = %__MODULE__{
      user_id: user_id,
      config: config,
      stats: %{
        documents_processed: 0,
        bytes_processed: 0,
        errors: 0
      }
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:extract, document}, _from, state) do
    case do_extract(document) do
      {:ok, result} ->
        new_stats = %{state.stats |
          documents_processed: state.stats.documents_processed + 1,
          bytes_processed: state.stats.bytes_processed + byte_size(document.content)
        }
        {:reply, {:ok, result}, %{state | stats: new_stats}}

      {:error, reason} = error ->
        Logger.error("[IngestionAgent:#{state.user_id}] Extraction failed: #{inspect(reason)}")
        new_stats = %{state.stats | errors: state.stats.errors + 1}
        {:reply, error, %{state | stats: new_stats}}
    end
  end

  @impl true
  def handle_call({:detect_type, filename, content}, _from, state) do
    result = detect_content_type(filename, content)
    {:reply, result, state}
  end

  # ===========================================================================
  # Extraction Implementation
  # ===========================================================================

  defp do_extract(document) do
    content_type = document[:content_type] || detect_content_type(document.filename, document.content)

    case content_type do
      "application/pdf" -> extract_pdf(document.content)
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document" -> extract_docx(document.content)
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" -> extract_xlsx(document.content)
      "text/csv" -> extract_csv(document.content)
      "text/html" -> extract_html(document.content)
      "text/markdown" -> extract_markdown(document.content)
      "text/plain" -> extract_plain_text(document.content)
      "application/json" -> extract_json(document.content)
      _ -> extract_plain_text(document.content)
    end
  end

  defp detect_content_type(filename, content) do
    # First try by extension
    ext = Path.extname(filename) |> String.downcase()

    case ext do
      ".pdf" -> "application/pdf"
      ".docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      ".xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
      ".csv" -> "text/csv"
      ".html" -> "text/html"
      ".htm" -> "text/html"
      ".md" -> "text/markdown"
      ".txt" -> "text/plain"
      ".json" -> "application/json"
      _ -> detect_by_magic_bytes(content)
    end
  end

  defp detect_by_magic_bytes(content) when is_binary(content) do
    case content do
      <<"%PDF", _::binary>> -> "application/pdf"
      <<"PK", _::binary>> -> "application/zip"  # Could be docx, xlsx
      <<"<!DOCTYPE", _::binary>> -> "text/html"
      <<"<html", _::binary>> -> "text/html"
      <<"{", _::binary>> -> "application/json"
      _ -> "text/plain"
    end
  end

  # ===========================================================================
  # Format-Specific Extractors
  # ===========================================================================

  defp extract_pdf(content) do
    # In production, use a proper PDF extraction library
    # For now, simulate extraction
    Logger.debug("[IngestionAgent] Extracting PDF content")

    # Would use: {:ok, text} = PdfExtract.extract(content)
    {:ok, %{
      text: "[Simulated PDF extraction - integrate with pdftotext or pdf-extract]",
      metadata: %{
        page_count: 1,
        format: "pdf"
      }
    }}
  end

  defp extract_docx(content) do
    # In production, use docx library
    Logger.debug("[IngestionAgent] Extracting DOCX content")

    # Would use docx library to extract
    {:ok, %{
      text: "[Simulated DOCX extraction - integrate with docx library]",
      metadata: %{
        format: "docx"
      }
    }}
  end

  defp extract_xlsx(content) do
    Logger.debug("[IngestionAgent] Extracting XLSX content")

    # Would use xlsxir library
    {:ok, %{
      text: "[Simulated XLSX extraction - integrate with xlsxir]",
      metadata: %{
        format: "xlsx",
        sheet_count: 1
      }
    }}
  end

  defp extract_csv(content) do
    Logger.debug("[IngestionAgent] Extracting CSV content")

    # Parse CSV and convert to text
    text = content
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.join("\n")

    {:ok, %{
      text: text,
      metadata: %{
        format: "csv",
        row_count: length(String.split(content, "\n"))
      }
    }}
  end

  defp extract_html(content) do
    Logger.debug("[IngestionAgent] Extracting HTML content")

    # Strip HTML tags for plain text
    text = content
    |> String.replace(~r/<script[^>]*>.*?<\/script>/s, "")
    |> String.replace(~r/<style[^>]*>.*?<\/style>/s, "")
    |> String.replace(~r/<[^>]+>/, " ")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()

    {:ok, %{
      text: text,
      metadata: %{
        format: "html"
      }
    }}
  end

  defp extract_markdown(content) do
    Logger.debug("[IngestionAgent] Extracting Markdown content")

    # Keep markdown structure but clean up
    text = content
    |> String.replace(~r/```[^`]+```/s, "[code block]")
    |> String.replace(~r/`[^`]+`/, "[inline code]")

    {:ok, %{
      text: text,
      metadata: %{
        format: "markdown"
      }
    }}
  end

  defp extract_plain_text(content) do
    Logger.debug("[IngestionAgent] Extracting plain text")

    text = content
    |> String.trim()
    |> normalize_whitespace()

    {:ok, %{
      text: text,
      metadata: %{
        format: "text",
        character_count: String.length(text),
        word_count: length(String.split(text)),
        language: detect_language(text)
      }
    }}
  end

  defp extract_json(content) do
    Logger.debug("[IngestionAgent] Extracting JSON content")

    case Jason.decode(content) do
      {:ok, data} ->
        # Flatten JSON to text representation
        text = json_to_text(data)
        {:ok, %{
          text: text,
          metadata: %{
            format: "json"
          }
        }}

      {:error, _} ->
        {:error, :invalid_json}
    end
  end

  # ===========================================================================
  # Helpers
  # ===========================================================================

  defp normalize_whitespace(text) do
    text
    |> String.replace(~r/\r\n/, "\n")
    |> String.replace(~r/[ \t]+/, " ")
    |> String.replace(~r/\n{3,}/, "\n\n")
  end

  defp detect_language(text) do
    # Simple language detection based on common words
    # In production, use a proper library like Paasaa
    text_lower = String.downcase(text)

    english_words = ["the", "and", "is", "in", "to", "of", "a", "for"]
    english_count = Enum.count(english_words, &String.contains?(text_lower, &1))

    if english_count >= 3, do: "en", else: "unknown"
  end

  defp json_to_text(data) when is_map(data) do
    Enum.map(data, fn {key, value} ->
      "#{key}: #{json_to_text(value)}"
    end)
    |> Enum.join("\n")
  end

  defp json_to_text(data) when is_list(data) do
    Enum.map(data, &json_to_text/1)
    |> Enum.join(", ")
  end

  defp json_to_text(data), do: to_string(data)
end
