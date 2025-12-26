defmodule Alem.Actors.Identity do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  # WHAT: Core identity structure for humans and AI agents
  schema "actor_identities" do
    field :actor_type, Ecto.Enum, values: [:human, :ai_agent]
    field :role, :string
    field :email, :string
    field :name, :string
    field :organization_id, :binary_id
    field :tenant_id, :binary_id
    field :capabilities, {:array, :string}, default: []
    field :permissions, :map, default: %{}
    field :ai_pairing_id, :binary_id  # Links human to AI agent
    field :status, Ecto.Enum, values: [:active, :inactive, :suspended], default: :active
    field :context_data, :map, default: %{}

    timestamps()
  end

  # WHY: Ensure data integrity and validation
  def changeset(identity, attrs) do
    identity
    |> cast(attrs, [:actor_type, :role, :email, :name, :organization_id, :tenant_id,
                    :capabilities, :permissions, :ai_pairing_id, :status, :context_data])
    |> validate_required([:actor_type, :role, :tenant_id])
    |> validate_email()
    |> validate_role_capabilities()
    |> unique_constraint(:email)
  end

  defp validate_email(changeset) do
    case get_field(changeset, :actor_type) do
      :human -> validate_required(changeset, [:email]) |> validate_format(:email, ~r/@/)
      :ai_agent -> changeset  # AI agents don't need email
    end
  end

  # WHAT: Validate that roles have appropriate capabilities
  defp validate_role_capabilities(changeset) do
    role = get_field(changeset, :role)
    capabilities = get_field(changeset, :capabilities) || []

    required_capabilities = get_required_capabilities_for_role(role)

    case Enum.all?(required_capabilities, &(&1 in capabilities)) do
      true -> changeset
      false -> add_error(changeset, :capabilities, "Missing required capabilities for role")
    end
  end

  # WHO: Maps roles to their required capabilities
  defp get_required_capabilities_for_role(role) do
    case role do
      "procurement_specialist" -> ["create_rfp", "evaluate_proposals", "manage_vendors"]
      "technical_evaluator" -> ["technical_assessment", "compliance_review", "specification_validation"]
      "finance_manager" -> ["budget_approval", "cost_analysis", "payment_authorization"]
      "ai_procurement_assistant" -> ["document_generation", "process_automation", "data_analysis"]
      "ai_technical_analysis" -> ["technical_scoring", "compliance_checking", "requirement_analysis"]
      _ -> []
    end
  end
end
