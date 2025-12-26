defmodule Alem.Storage.ObjectStore do
  @moduledoc """
  Object Storage Interface (S3/Minio)

  Handles raw file storage with user namespace isolation.
  """

  require Logger

  @doc """
  Store an object.
  """
  def put(bucket, key, content, opts \\ %{}) do
    Logger.debug("[ObjectStore] PUT #{bucket}/#{key}")

    # In production, use ExAws.S3
    # ExAws.S3.put_object(bucket, key, content, opts) |> ExAws.request()

    # For now, simulate
    :ok
  end

  @doc """
  Get an object.
  """
  def get(bucket, key) do
    Logger.debug("[ObjectStore] GET #{bucket}/#{key}")

    # ExAws.S3.get_object(bucket, key) |> ExAws.request()
    {:ok, "simulated content"}
  end

  @doc """
  Delete an object.
  """
  def delete(bucket, key) do
    Logger.debug("[ObjectStore] DELETE #{bucket}/#{key}")

    # ExAws.S3.delete_object(bucket, key) |> ExAws.request()
    :ok
  end

  @doc """
  List objects with prefix.
  """
  def list(bucket, prefix \\ "") do
    Logger.debug("[ObjectStore] LIST #{bucket}/#{prefix}")

    # ExAws.S3.list_objects(bucket, prefix: prefix) |> ExAws.request()
    {:ok, []}
  end

  @doc """
  Generate a presigned URL for upload.
  """
  def presigned_upload_url(bucket, key, opts \\ []) do
    expires_in = Keyword.get(opts, :expires_in, 3600)

    # ExAws.S3.presigned_url(:put, bucket, key, expires_in: expires_in)
    {:ok, "https://#{bucket}.s3.amazonaws.com/#{key}?signature=xxx"}
  end

  @doc """
  Generate a presigned URL for download.
  """
  def presigned_download_url(bucket, key, opts \\ []) do
    expires_in = Keyword.get(opts, :expires_in, 3600)

    {:ok, "https://#{bucket}.s3.amazonaws.com/#{key}?signature=xxx"}
  end
end
