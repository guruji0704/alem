defmodule Alem.Storage do
  @moduledoc """
  Storage - Multi-Backend Data Storage Coordination
  ==================================================

  This module provides a unified interface to multiple storage backends:

  - **ObjectStore**: S3/Minio for raw files
  - **DocumentStore**: CouchDB for JSON documents
  - **RelationalStore**: PostgreSQL for structured data
  - **VectorStore**: pgvector for embeddings
  """
end
