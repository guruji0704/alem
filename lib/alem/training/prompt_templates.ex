defmodule Alem.Training.PromptTemplates do
  @moduledoc """
  WHY: Provide structured prompts for junior developers to learn effectively
  WHAT: Templates that incorporate 5W+1H framework for comprehensive learning
  HOW: Progressive complexity from basic CRUD to advanced AI integration
  """

  # WHO: Templates for understanding actor roles and responsibilities
  def actor_role_prompt(role, domain \\ "procurement") do
    """
    # AI PROMPT: Actor Role Implementation

    CONTEXT: Building alem.ai #{domain} platform
    ACTOR ROLE: #{role}

    WHO: Define the #{role} actor with:
    - Primary responsibilities in #{domain}
    - Required capabilities and permissions
    - Interaction patterns with other actors
    - AI agent pairing for augmented capabilities

    WHAT: Implement the complete actor system including:
    - Authentication and authorization logic
    - Business logic specific to #{role}
    - Data access patterns and restrictions
    - Real-time collaboration features

    WHEN: Handle time-based scenarios like:
    - Workflow state transitions
    - Approval timing and dependencies
    - Deadline management and alerts
    - Audit trail and history tracking

    WHERE: Integration points within the system:
    - Phoenix LiveView interfaces
    - Database schema and relationships
    - PubSub channels for real-time updates
    - External system integrations

    WHY: Business justification for features:
    - Compliance and regulatory requirements
    - Process efficiency and automation
    - Risk mitigation and control
    - User experience and adoption

    HOW: Technical implementation approach:
    - Elixir/OTP patterns and supervision trees
    - Phoenix LiveView real-time features
    - Authorization policy engine integration
    - Performance optimization and scaling

    EXPECTED DELIVERABLES:
    1. Actor identity schema and validations
    2. Authorization policies and permissions
    3. Business logic modules with comprehensive tests
    4. LiveView interface with real-time collaboration
    5. Integration with AI agents for augmented capabilities
    6. Performance benchmarks and optimization
    """
  end

  # WHAT: Templates for digital asset processing
  def digital_asset_prompt(asset_type, domain, transformation) do
    """
    # AI PROMPT: Digital Asset Processing System

    CONTEXT: alem.ai intelligent asset processing
    ASSET TYPE: #{asset_type}
    DOMAIN: #{domain}
    TRANSFORMATION: #{transformation}

    WHO: Define asset actor capabilities:
    - Asset type-specific intelligence
    - Domain expertise integration
    - AI agent coordination
    - User interaction patterns

    WHAT: Implement asset processing pipeline:
    - Content extraction and analysis
    - Transformation algorithms
    - Output generation and validation
    - Quality metrics and confidence scoring

    WHEN: Handle processing scenarios:
    - Real-time vs batch processing
    - Concurrent access and updates
    - Version control and history
    - Performance monitoring and optimization

    WHERE: System integration points:
    - Storage backend (S3, local, etc.)
    - AI/ML model integration
    - Real-time UI updates via LiveView
    - External API integrations

    WHY: Business value and requirements:
    - Process automation and efficiency
    - Data quality and consistency
    - Compliance and audit requirements
    - User experience and productivity

    HOW: Technical implementation:
    - GenServer actor pattern for stateful processing
    - AI agent coordination and communication
    - Error handling and recovery
    - Performance optimization and caching

    EXAMPLE SCENARIO:
    "Transform a #{asset_type} in #{domain} context to generate #{transformation}
    with 95% accuracy, real-time feedback, and comprehensive audit trail"

    DELIVERABLES:
    1. Asset actor GenServer implementation
    2. Transformation algorithm with AI integration
    3. Real-time LiveView interface
    4. Comprehensive test suite with edge cases
    5. Performance benchmarks and optimization
    6. Documentation and usage examples
    """
  end

  # HOW: Templates for AI agent development
  def ai_agent_prompt(agent_type, capabilities, domain) do
    """
    # AI PROMPT: AI Agent Development

    CONTEXT: alem.ai intelligent automation
    AGENT TYPE: #{agent_type}
    CAPABILITIES: #{Enum.join(capabilities, ", ")}
    DOMAIN: #{domain}

    WHO: Define agent persona and behavior:
    - Specialized domain expertise
    - Human collaboration patterns
    - Learning and adaptation mechanisms
    - Performance characteristics

    WHAT: Implement agent intelligence:
    - Core analysis algorithms
    - Domain-specific knowledge integration
    - Decision-making and recommendation logic
    - Quality assurance and validation

    WHEN: Handle agent lifecycle:
    - Dynamic spawning and termination
    - Real-time analysis and response
    - Batch processing and optimization
    - Learning from feedback and outcomes

    WHERE: Agent integration architecture:
    - Supervision tree and fault tolerance
    - Communication with asset actors
    - Human-AI collaboration interfaces
    - External AI/ML service integration

    WHY: Agent value proposition:
    - Automation of repetitive tasks
    - Enhanced accuracy and consistency
    - 24/7 availability and scalability
    - Continuous learning and improvement

    HOW: Technical implementation:
    - GenServer pattern for stateful behavior
    - AI/ML model integration and inference
    - Performance monitoring and optimization
    - Error handling and graceful degradation

    TRAINING SCENARIOS:
    1. #{agent_type} analyzes complex #{domain} data
    2. Agent provides recommendations with confidence scores
    3. Human provides feedback for continuous learning
    4. Agent coordinates with other agents for comprehensive analysis

    DELIVERABLES:
    1. AI agent GenServer with #{agent_type} capabilities
    2. Domain-specific analysis algorithms
    3. Human-AI collaboration interface
    4. Learning and feedback mechanisms
    5. Performance metrics and monitoring
    6. Integration tests with real-world scenarios
    """
  end

  # WHEN: Templates for real-time collaboration features
  def collaboration_prompt(scenario, actors, features) do
    """
    # AI PROMPT: Real-time Collaboration System

    CONTEXT: alem.ai multi-actor collaboration
    SCENARIO: #{scenario}
    ACTORS: #{Enum.join(actors, ", ")}
    FEATURES: #{Enum.join(features, ", ")}

    WHO: Define collaboration participants:
    - Human actor roles and responsibilities
    - AI agent capabilities and contributions
    - Permission levels and access controls
    - Interaction patterns and workflows

    WHAT: Implement collaboration features:
    - Real-time state synchronization
    - Conflict resolution mechanisms
    - Activity awareness and notifications
    - Decision tracking and audit

    WHEN: Handle collaboration timing:
    - Concurrent access and updates
    - Session management and timeouts
    - Workflow state transitions
    - Escalation and approval processes

    WHERE: Technical infrastructure:
    - Phoenix LiveView for real-time UI
    - PubSub for actor communication
    - Database for persistent state
    - External integrations as needed

    WHY: Collaboration benefits:
    - Improved decision quality
    - Faster process execution
    - Enhanced transparency and accountability
    - Better resource utilization

    HOW: Implementation approach:
    - Event-driven architecture with PubSub
    - Optimistic concurrency control
    - Real-time UI updates and feedback
    - Comprehensive testing with multiple users

    USE CASE EXAMPLE:
    "#{scenario} involving #{Enum.join(actors, ", ")} collaborating on
    #{Enum.join(features, ", ")} with real-time updates and conflict resolution"

    DELIVERABLES:
    1. Multi-actor LiveView collaboration interface
    2. Real-time synchronization and conflict resolution
    3. Activity tracking and audit trail
    4. Permission-based feature access
    5. Performance optimization for concurrent users
    6. Integration tests with realistic scenarios
    """
  end

  # WHERE: Templates for system integration
  def integration_prompt(system_a, system_b, integration_type) do
    """
    # AI PROMPT: System Integration Development

    CONTEXT: alem.ai platform integration
    SYSTEM A: #{system_a}
    SYSTEM B: #{system_b}
    INTEGRATION TYPE: #{integration_type}

    WHO: Define integration stakeholders:
    - Actors affected by integration
    - System administrators and operators
    - End users and their workflows
    - External system owners

    WHAT: Implement integration solution:
    - Data mapping and transformation
    - API design and implementation
    - Error handling and retry logic
    - Monitoring and alerting

    WHEN: Handle integration timing:
    - Real-time vs batch synchronization
    - Retry schedules and backoff strategies
    - Maintenance windows and downtime
    - Version compatibility and upgrades

    WHERE: Technical architecture:
    - Integration middleware and adapters
    - Message queues and async processing
    - Database synchronization patterns
    - Security and authentication layers

    WHY: Integration business value:
    - Process automation and efficiency
    - Data consistency and accuracy
    - User experience improvements
    - Compliance and audit requirements

    HOW: Implementation strategy:
    - Design patterns and best practices
    - Testing strategy for integration scenarios
    - Deployment and rollback procedures
    - Performance monitoring and optimization

    INTEGRATION REQUIREMENTS:
    1. Reliable data synchronization between #{system_a} and #{system_b}
    2. #{integration_type} with appropriate error handling
    3. Security and compliance considerations
    4. Performance and scalability requirements
    5. Monitoring and alerting capabilities

    DELIVERABLES:
    1. Integration adapter and middleware
    2. Data transformation and validation logic
    3. Error handling and retry mechanisms
    4. Monitoring and alerting system
    5. Comprehensive integration tests
    6. Documentation and runbooks
    """
  end
end
