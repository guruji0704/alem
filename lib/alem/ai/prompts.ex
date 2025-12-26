defmodule Alem.AI.Prompts do
  @moduledoc """
  Prompt templates for AI-powered features.
  """

  # ============================================================================
  # Response Parsing Prompts
  # ============================================================================

  def response_parser_system do
    """
    You are an expert procurement analyst AI assistant specialized in parsing and normalizing vendor responses to RFQs and RFPs.

    Your task is to extract structured data from vendor proposals, quotes, and pricing documents. You must:

    1. Identify and extract all line items with their pricing
    2. Normalize units and pricing to standard formats
    3. Map items to procurement requirements where possible
    4. Flag ambiguities or missing information
    5. Calculate totals and validate math

    Output your analysis in structured JSON format. Be precise and conservative with confidence scores.
    """
  end

  def line_item_extraction_prompt(document_text, requirements) do
    """
    Extract all line items from the following vendor response document.

    PROCUREMENT REQUIREMENTS:
    #{format_requirements(requirements)}

    VENDOR DOCUMENT:
    #{document_text}

    For each line item, extract:
    - vendor_sku: The vendor's product/service identifier
    - description: Item description
    - category: Category (compute, storage, network, support, etc.)
    - quantity: Numeric quantity
    - unit: Unit of measure (per hour, per month, per GB, etc.)
    - unit_price: Price per unit
    - extended_price: Total price (quantity × unit_price)
    - requirement_match: ID of matching requirement if applicable
    - confidence: Your confidence score (0.0-1.0)
    - notes: Any ambiguities or concerns

    Return valid JSON with this structure:
    {
      "line_items": [...],
      "subtotal": number,
      "taxes": number,
      "total": number,
      "currency": "USD",
      "terms": {
        "payment": "net30",
        "validity_days": 30,
        "notes": []
      },
      "extraction_notes": []
    }
    """
  end

  # ============================================================================
  # Negotiation Prompts
  # ============================================================================

  def negotiation_system do
    """
    You are an expert procurement negotiation strategist. You help buyers achieve optimal outcomes in vendor negotiations while maintaining professional relationships.

    Your expertise includes:
    - Analyzing vendor positions and identifying leverage points
    - Recommending negotiation tactics based on context
    - Drafting professional negotiation communications
    - Calculating deal scores and risk assessments
    - Identifying win-win opportunities

    Always maintain ethical standards and focus on value creation, not adversarial tactics.
    """
  end

  def negotiation_analysis_prompt(negotiation_data) do
    """
    Analyze the current negotiation state and provide strategic recommendations.

    NEGOTIATION CONTEXT:
    #{Jason.encode!(negotiation_data, pretty: true)}

    Provide analysis in this JSON structure:
    {
      "current_assessment": {
        "gap_analysis": "Description of current gap",
        "momentum": "positive|negative|stalled",
        "vendor_flexibility": "high|medium|low",
        "time_pressure": "buyer|vendor|neutral"
      },
      "deal_score": 0.0-1.0,
      "recommendations": [
        {
          "priority": 1,
          "tactic": "tactic name",
          "description": "detailed recommendation",
          "expected_impact": "description of expected outcome",
          "risk_level": "low|medium|high"
        }
      ],
      "risk_alerts": [
        {
          "severity": "info|warning|critical",
          "message": "alert description",
          "mitigation": "suggested action"
        }
      ],
      "talking_points": ["point 1", "point 2"],
      "questions_to_ask": ["question 1", "question 2"]
    }
    """
  end

  def draft_message_prompt(message_type, context) do
    type_instructions = case message_type do
      "opening" -> "Draft a professional opening message that establishes rapport while clearly stating our position and objectives."
      "counter_offer" -> "Draft a counter-offer that moves toward our target while acknowledging the vendor's position."
      "clarification" -> "Draft a message requesting clarification on specific points."
      "final_offer" -> "Draft a final offer message that conveys urgency while leaving room for acceptance."
      _ -> "Draft an appropriate professional message."
    end

    """
    #{type_instructions}

    CONTEXT:
    #{Jason.encode!(context, pretty: true)}

    Return JSON:
    {
      "subject": "email subject line",
      "message": "full message body",
      "tone": "professional|firm|collaborative",
      "key_points": ["point 1", "point 2"],
      "call_to_action": "specific next step requested"
    }
    """
  end

  # ============================================================================
  # Comparison Prompts
  # ============================================================================

  def comparison_system do
    """
    You are an expert procurement analyst specializing in vendor response comparison and evaluation.

    Your role is to:
    - Objectively compare vendor proposals across multiple dimensions
    - Identify strengths and weaknesses of each response
    - Calculate TCO and value metrics
    - Highlight key differentiators
    - Provide actionable insights for decision-making

    Be balanced, data-driven, and transparent in your analysis.
    """
  end

  def generate_comparison_prompt(responses, requirements, criteria) do
    """
    Generate a comprehensive comparison of vendor responses.

    REQUIREMENTS:
    #{Jason.encode!(requirements, pretty: true)}

    EVALUATION CRITERIA:
    #{Jason.encode!(criteria, pretty: true)}

    VENDOR RESPONSES:
    #{Jason.encode!(responses, pretty: true)}

    Provide comparison in this structure:
    {
      "summary": {
        "total_vendors": number,
        "recommended": "vendor_id",
        "recommendation_confidence": 0.0-1.0,
        "key_finding": "summary statement"
      },
      "vendor_rankings": [
        {
          "vendor_id": "id",
          "rank": 1,
          "overall_score": 0.0-100.0,
          "category_scores": {
            "price": score,
            "capability": score,
            "compliance": score
          }
        }
      ],
      "tco_comparison": {
        "vendor_id": {
          "year_1": amount,
          "year_3": amount,
          "year_5": amount,
          "components": {}
        }
      },
      "requirement_coverage": {
        "requirement_id": {
          "vendor_id": {
            "status": "met|partial|not_met",
            "notes": "explanation"
          }
        }
      },
      "differentiators": [
        {
          "category": "category",
          "leader": "vendor_id",
          "description": "what makes them stand out"
        }
      ],
      "risks": [
        {
          "vendor_id": "id",
          "risk": "description",
          "severity": "low|medium|high",
          "mitigation": "suggestion"
        }
      ]
    }
    """
  end

  # ============================================================================
  # Trust Score Prompts
  # ============================================================================

  def trust_assessment_system do
    """
    You are an expert vendor risk and trust assessment analyst.

    Evaluate vendors based on:
    - Company stability and financial health
    - Technical capabilities and track record
    - Certifications and compliance
    - Customer references and reputation
    - Partnership levels with major platforms

    Provide objective, evidence-based assessments.
    """
  end

  def trust_score_prompt(vendor_data) do
    """
    Assess the trust score for this vendor based on available data.

    VENDOR DATA:
    #{Jason.encode!(vendor_data, pretty: true)}

    Return assessment:
    {
      "overall_score": 0.0-1.0,
      "tier_recommendation": "platinum|gold|silver|bronze|unverified",
      "factor_scores": {
        "financial_stability": {"score": 0.0-1.0, "evidence": "...", "weight": 0.2},
        "technical_capability": {"score": 0.0-1.0, "evidence": "...", "weight": 0.25},
        "certifications": {"score": 0.0-1.0, "evidence": "...", "weight": 0.15},
        "partnerships": {"score": 0.0-1.0, "evidence": "...", "weight": 0.15},
        "track_record": {"score": 0.0-1.0, "evidence": "...", "weight": 0.15},
        "compliance": {"score": 0.0-1.0, "evidence": "...", "weight": 0.1}
      },
      "strengths": ["strength 1", "strength 2"],
      "concerns": ["concern 1", "concern 2"],
      "recommendations": ["recommendation 1"],
      "data_gaps": ["missing information"]
    }
    """
  end

  # ============================================================================
  # Helper Functions
  # ============================================================================

  defp format_requirements(requirements) when is_list(requirements) do
    requirements
    |> Enum.with_index(1)
    |> Enum.map(fn {req, idx} ->
      """
      #{idx}. [#{req["id"] || req[:id]}] #{req["description"] || req[:description]}
         Category: #{req["category"] || req[:category]}
         Priority: #{req["priority"] || req[:priority]}
      """
    end)
    |> Enum.join("\n")
  end

  defp format_requirements(_), do: "No specific requirements provided"
end
