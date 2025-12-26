# ============================================================================
# 2. JOURNEY TEMPLATES - Stakeholder-Specific Journeys
# ============================================================================

defmodule Alem.Onboarding.Journeys.CustomerOrganization do
  @moduledoc """
  Onboarding journey template for Customer Organizations (Buyers/Procurement Teams).

  ## Journey Phases

  1. **Organization Setup** (Day 1-3)
     - Account configuration
     - Team member invitations
     - Branding and customization

  2. **Platform Training** (Day 3-7)
     - Core feature walkthrough
     - RFP/RFQ creation training
     - Vendor management basics

  3. **First Procurement** (Day 7-14)
     - Guided first RFP creation
     - Vendor invite assistance
     - Evaluation workflow

  4. **Advanced Features** (Day 14-30)
     - AI recommendations
     - Analytics and reporting
     - Integrations setup
  """

  def template do
    %{
      id: "customer_org_journey_v1",
      name: "Customer Organization Onboarding",
      stakeholder_type: :customer_organization,
      estimated_duration_days: 30,
      phases: [
        organization_setup_phase(),
        platform_training_phase(),
        first_procurement_phase(),
        advanced_features_phase()
      ],
      steps: build_all_steps(),
      automation_rules: automation_rules(),
      success_criteria: success_criteria()
    }
  end

  defp organization_setup_phase do
    %{
      id: "org_setup",
      name: "Organization Setup",
      description: "Configure your organization and invite your team",
      estimated_duration: "2-3 days",
      steps: [
        %{
          id: "complete_org_profile",
          name: "Complete Organization Profile",
          description: "Add your company details, logo, and preferences",
          type: :form,
          required: true,
          estimated_time: "10 minutes",
          ai_assistance: true,
          validation: [:company_name, :industry, :size, :address]
        },
        %{
          id: "invite_team_members",
          name: "Invite Team Members",
          description: "Add your procurement team members",
          type: :action,
          required: false,
          estimated_time: "5 minutes",
          minimum_count: 0,
          ai_suggestions: true
        },
        %{
          id: "configure_approval_workflow",
          name: "Configure Approval Workflow",
          description: "Set up your procurement approval hierarchy",
          type: :configuration,
          required: true,
          estimated_time: "15 minutes",
          template_available: true
        },
        %{
          id: "connect_integrations",
          name: "Connect Integrations",
          description: "Link your ERP, accounting, or other systems",
          type: :integration,
          required: false,
          estimated_time: "20 minutes",
          supported_integrations: [:sap, :oracle, :netsuite, :quickbooks]
        }
      ]
    }
  end

  defp platform_training_phase do
    %{
      id: "platform_training",
      name: "Platform Training",
      description: "Learn the core features of alem.ai",
      estimated_duration: "3-4 days",
      steps: [
        %{
          id: "watch_intro_video",
          name: "Watch Introduction Video",
          description: "5-minute overview of the platform",
          type: :video,
          required: true,
          estimated_time: "5 minutes",
          video_url: "/training/intro-overview"
        },
        %{
          id: "interactive_tour",
          name: "Complete Interactive Tour",
          description: "Guided walkthrough of key features",
          type: :interactive_tour,
          required: true,
          estimated_time: "15 minutes",
          checkpoints: 8
        },
        %{
          id: "rfp_creation_tutorial",
          name: "RFP Creation Tutorial",
          description: "Learn to create effective RFPs",
          type: :tutorial,
          required: true,
          estimated_time: "20 minutes",
          includes_practice: true
        },
        %{
          id: "vendor_management_basics",
          name: "Vendor Management Basics",
          description: "Learn to manage and evaluate vendors",
          type: :tutorial,
          required: true,
          estimated_time: "15 minutes"
        }
      ]
    }
  end

  defp first_procurement_phase do
    %{
      id: "first_procurement",
      name: "Your First Procurement",
      description: "Create and run your first procurement event",
      estimated_duration: "5-7 days",
      steps: [
        %{
          id: "create_first_rfp",
          name: "Create Your First RFP",
          description: "Create a real or practice RFP with AI assistance",
          type: :guided_action,
          required: true,
          estimated_time: "30 minutes",
          ai_copilot: true,
          templates_available: true
        },
        %{
          id: "invite_vendors",
          name: "Invite Vendors",
          description: "Invite vendors to respond to your RFP",
          type: :action,
          required: true,
          estimated_time: "10 minutes",
          ai_suggestions: true
        },
        %{
          id: "evaluate_responses",
          name: "Evaluate Responses",
          description: "Learn to evaluate and score vendor responses",
          type: :guided_action,
          required: true,
          estimated_time: "20 minutes",
          ai_scoring: true
        },
        %{
          id: "complete_first_award",
          name: "Complete First Award",
          description: "Award your first contract",
          type: :milestone,
          required: false,
          celebration: true
        }
      ]
    }
  end

  defp advanced_features_phase do
    %{
      id: "advanced_features",
      name: "Advanced Features",
      description: "Unlock the full power of alem.ai",
      estimated_duration: "2 weeks",
      steps: [
        %{
          id: "explore_ai_recommendations",
          name: "Explore AI Recommendations",
          description: "Discover AI-powered vendor matching and pricing insights",
          type: :exploration,
          required: false,
          estimated_time: "20 minutes"
        },
        %{
          id: "setup_analytics_dashboard",
          name: "Set Up Analytics Dashboard",
          description: "Configure your procurement analytics",
          type: :configuration,
          required: false,
          estimated_time: "15 minutes"
        },
        %{
          id: "advanced_workflow_automation",
          name: "Advanced Workflow Automation",
          description: "Automate routine procurement tasks",
          type: :tutorial,
          required: false,
          estimated_time: "25 minutes"
        }
      ]
    }
  end

  defp build_all_steps do
    # Flatten all steps from all phases
    [
      organization_setup_phase(),
      platform_training_phase(),
      first_procurement_phase(),
      advanced_features_phase()
    ]
    |> Enum.flat_map(& &1.steps)
  end

  defp automation_rules do
    %{
      welcome_email: %{trigger: :journey_start, delay: 0},
      day_3_checkin: %{trigger: :time_based, delay: {3, :days}},
      inactive_reminder: %{trigger: :inactivity, threshold: {2, :days}},
      milestone_celebration: %{trigger: :milestone_reached},
      completion_celebration: %{trigger: :journey_complete}
    }
  end

  defp success_criteria do
    %{
      minimum_completion: 80,
      required_steps: ["complete_org_profile", "interactive_tour", "create_first_rfp"],
      time_to_value_target: {14, :days},
      engagement_threshold: 5  # minimum number of platform actions
    }
  end
end
