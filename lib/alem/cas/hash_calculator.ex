defmodule Alem.CAS.HashCalculator do
  @moduledoc """
  Calculates SHA-256 hash for content-addressable storage.
  Uses streaming for memory efficiency with large files.
  """

  @chunk_size 64 * 1024  # 64KB chunks

  @doc """
  Calculate SHA-256 hash from file content (binary).
  For small files loaded into memory.
  """
  def calculate_hash(content) when is_binary(content) do
    :crypto.hash(:sha256, content)
    |> Base.encode16(case: :lower)
  end

  @doc """
  Calculate SHA-256 hash from file path (streaming).
  Memory-efficient for large files.
  """
  def calculate_hash_from_file(file_path) do
    File.stream!(file_path, [], @chunk_size)
    |> Enum.reduce(:crypto.hash_init(:sha256), fn chunk, acc ->
      :crypto.hash_update(acc, chunk)
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  @doc """
  Calculate SHA-256 hash from upload struct.
  """
  def calculate_hash_from_upload(%Plug.Upload{path: path}) do
    calculate_hash_from_file(path)
  end
end
