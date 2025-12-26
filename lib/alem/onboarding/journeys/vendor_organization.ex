defmodule Alem.Onboarding.Journeys.VendorOrganization do
  @moduledoc """
  Onboarding journey for Vendor Organizations (Suppliers).

  Focused on quick time-to-value:
  - Fast profile setup
  - SKU/catalog upload
  - First bid submission
  """

  def template do
    %{
      id: "vendor_org_journey_v1",
      name: "Vendor Organization Onboarding",
      stakeholder_type: :vendor_organization,
      estimated_duration_days: 7,
      phases: [
        quick_setup_phase(),
        catalog_setup_phase(),
        first_bid_phase()
      ],
      steps: build_all_steps(),
      incentives: vendor_incentives()
    }
  end

  defp quick_setup_phase do
    %{
      id: "quick_setup",
      name: "Quick Setup",
      description: "Get your vendor profile ready in minutes",
      estimated_duration: "30 minutes",
      steps: [
        %{
          id: "company_profile",
          name: "Complete Company Profile",
          description: "Add your company information",
          type: :form,
          required: true,
          estimated_time: "10 minutes",
          auto_fill_from: [:linkedin, :website_scrape]
        },
        %{
          id: "capabilities_matrix",
          name: "Define Capabilities",
          description: "Tell us what you offer",
          type: :selection,
          required: true,
          estimated_time: "5 minutes",
          ai_suggestions: true
        },
        %{
          id: "certifications",
          name: "Upload Certifications",
          description: "Add your business certifications",
          type: :document_upload,
          required: false,
          estimated_time: "10 minutes",
          verification: :automated
        }
      ]
    }
  end

  defp catalog_setup_phase do
    %{
      id: "catalog_setup",
      name: "Catalog Setup",
      description: "Upload your products and services",
      estimated_duration: "1-2 days",
      steps: [
        %{
          id: "upload_catalog",
          name: "Upload Product Catalog",
          description: "Upload your SKU catalog or price list",
          type: :bulk_upload,
          required: false,
          estimated_time: "15 minutes",
          supported_formats: [:csv, :xlsx, :json],
          ai_mapping: true,
          incentive: "catalog_completion_bonus"
        },
        %{
          id: "pricing_setup",
          name: "Configure Pricing",
          description: "Set up pricing tiers and discounts",
          type: :configuration,
          required: false,
          estimated_time: "20 minutes"
        }
      ]
    }
  end

  defp first_bid_phase do
    %{
      id: "first_bid",
      name: "Submit First Bid",
      description: "Respond to your first RFP",
      estimated_duration: "1-2 days",
      steps: [
        %{
          id: "browse_opportunities",
          name: "Browse Opportunities",
          description: "Find RFPs matching your capabilities",
          type: :exploration,
          required: true,
          estimated_time: "10 minutes",
          ai_matching: true
        },
        %{
          id: "submit_first_proposal",
          name: "Submit First Proposal",
          description: "Respond to an RFP",
          type: :guided_action,
          required: true,
          estimated_time: "30 minutes",
          ai_copilot: true,
          incentive: "first_bid_bonus"
        }
      ]
    }
  end

  defp build_all_steps do
    [quick_setup_phase(), catalog_setup_phase(), first_bid_phase()]
    |> Enum.flat_map(& &1.steps)
  end

  defp vendor_incentives do
    %{
      catalog_completion_bonus: %{
        type: :platform_credits,
        amount: 100,
        condition: "Complete SKU catalog with 50+ items"
      },
      first_bid_bonus: %{
        type: :visibility_boost,
        duration: {7, :days},
        condition: "Submit first qualified proposal"
      },
      profile_completion_bonus: %{
        type: :badge,
        name: "Verified Vendor",
        condition: "100% profile completion + certification upload"
      }
    }
  end
end
