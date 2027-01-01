# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Social local operation policy' do
  components = %w[Apprenticeship Attachment Calibration Conflict Conscience Consent Entrainment Governance JointAttention
                  Mentalizing Mirror MirrorSystem MoralReasoning PerspectiveShifting Social SocialLearning Symbiosis TheoryOfMind Trust]
  runners = {
    'Legion::Extensions::Agentic::Social::Apprenticeship::Runners::CognitiveApprenticeship'  => %w[
      active_apprenticeships
      apprentice_apprenticeships
      cognitive_apprenticeship_stats
      conduct_apprenticeship_session
      create_apprenticeship
      domain_apprenticeships
      graduated_apprenticeships
      mentor_apprenticeships
      recommend_apprenticeship_method
      update_cognitive_apprenticeship
    ],
    'Legion::Extensions::Agentic::Social::Attachment::Runners::Attachment'                   => %w[
      attachment_stats
      reflect_on_bonds
      update_attachment
    ],
    'Legion::Extensions::Agentic::Social::Calibration::Runners::Calibration'                 => %w[
      calibration_stats
      calibration_weights
      detect_explicit_feedback
      extract_preferences_via_llm
      promote_partner_knowledge
      record_advisory_meta
      sync_partner_knowledge
      update_calibration
    ],
    'Legion::Extensions::Agentic::Social::Conflict::Runners::Conflict'                       => %w[
      active_conflicts
      add_exchange
      check_stale_conflicts
      get_conflict
      recommended_posture
      register_conflict
      resolve_conflict
    ],
    'Legion::Extensions::Agentic::Social::Conscience::Runners::Conscience'                   => %w[
      conscience_stats
      moral_dilemmas
      moral_evaluate
      moral_history
      moral_status
      update_moral_outcome
    ],
    'Legion::Extensions::Agentic::Social::Consent::Runners::Consent'                         => %w[
      apply_tier_change
      approve_promotion
      check_consent
      consent_status
      evaluate_all_tiers
      evaluate_and_apply_tiers
      evaluate_tier_change
      expire_pending_approvals
      record_action
      reject_promotion
      request_autonomous_approval
    ],
    'Legion::Extensions::Agentic::Social::Entrainment::Runners::CognitiveEntrainment'        => %w[
      cognitive_entrainment_stats
      create_entrainment_pairing
      domain_entrainment
      entrained_partners
      overall_entrainment_level
      pairings_for_agent
      record_entrainment_interaction
      strongest_entrainment_pairings
      update_cognitive_entrainment
    ],
    'Legion::Extensions::Agentic::Social::Governance::Runners::Governance'                   => %w[
      create_proposal
      get_proposal
      open_proposals
      review_transition
      timeout_proposals
      validate_action
      vote_on_proposal
    ],
    'Legion::Extensions::Agentic::Social::Governance::Runners::ShadowAi'                     => %w[
      check_airb_compliance
      check_llm_bypass_indicators
      full_scan
      scan_unregistered_extensions
    ],
    'Legion::Extensions::Agentic::Social::JointAttention::Runners::JointAttention'           => %w[
      attention_targets_for
      create_attention_target
      direct_attention
      establish_mutual_awareness
      join_attention
      joint_attention_stats
      leave_attention
      shared_focus
      update_gaze
      update_joint_attention
    ],
    'Legion::Extensions::Agentic::Social::Mentalizing::Runners::Mentalizing'                 => %w[
      attribute_belief
      beliefs_about_agent
      beliefs_for_agent
      check_alignment
      detect_false_belief
      mentalizing_stats
      project_belief
      recursive_belief_lookup
      update_mentalizing
    ],
    'Legion::Extensions::Agentic::Social::Mirror::Runners::Observe'                          => %w[
      list_events
      observe_action
    ],
    'Legion::Extensions::Agentic::Social::Mirror::Runners::Resonance'                        => %w[
      decay_resonances
      empathic_resonance
      resonance_summary
    ],
    'Legion::Extensions::Agentic::Social::Mirror::Runners::Simulate'                         => %w[
      record_simulation_accuracy
      simulate_action
      simulation_history
    ],
    'Legion::Extensions::Agentic::Social::MirrorSystem::Runners::Mirror'                     => %w[
      imitate_behavior
      mirror_stats
      observations_for
      observations_in
      observe_behavior
      repertoire_status
      report_imitation_outcome
      strongest_mirrors
      update_mirror
    ],
    'Legion::Extensions::Agentic::Social::MoralReasoning::Runners::MoralReasoning'           => %w[
      add_moral_principle
      apply_ethical_framework
      check_moral_development
      evaluate_moral_action
      moral_foundation_profile
      moral_reasoning_stats
      moral_stage_info
      pose_moral_dilemma
      resolve_moral_dilemma
      update_moral_reasoning
    ],
    'Legion::Extensions::Agentic::Social::PerspectiveShifting::Runners::PerspectiveShifting' => %w[
      add_perspective
      add_situation
      blind_spots
      coverage_score
      dominant_view
      engine_status
      generate_view
      get_perspective
      list_perspectives
      list_situations
      most_divergent_pair
      perspective_agreement
      synthesize
      views_for_situation
    ],
    'Legion::Extensions::Agentic::Social::Social::Runners::Social'                           => %w[
      agent_reputation
      group_status
      join_group
      leave_group
      reciprocity_status
      record_exchange
      report_violation
      social_stats
      social_status
      update_reputation
      update_social
    ],
    'Legion::Extensions::Agentic::Social::SocialLearning::Runners::SocialLearning'           => %w[
      best_model_agents
      domain_models
      observe_agent_behavior
      register_model_agent
      reinforce_reproduction
      reproduce_observed_behavior
      reproducible_behaviors
      retained_behaviors
      social_learning_stats
      update_social_learning
    ],
    'Legion::Extensions::Agentic::Social::Symbiosis::Runners::CognitiveSymbiosis'            => %w[
      activate
      create_bond
      detect_parasites
      ecosystem_report
      health_status
      list_bonds
    ],
    'Legion::Extensions::Agentic::Social::TheoryOfMind::Runners::TheoryOfMind'               => %w[
      check_false_beliefs
      compare_agents
      mental_state
      observe_agent
      perspective_take
      predict_behavior
      record_outcome
      tom_stats
      update_theory_of_mind
    ],
    'Legion::Extensions::Agentic::Social::Trust::Runners::Trust'                             => %w[
      decay_trust
      delegatable_agents
      get_trust
      record_trust_interaction
      reinforce_trust_dimension
      trust
      trust_status
      trusted_agents
    ]
  }

  components.each do |name|
    it "keeps #{name} local without disabling its scheduled actors" do
      component = Legion::Extensions::Agentic::Social.const_get(name, false)
      expect(component.remote_invocable?).to be(false)
      expect(component.mcp_tools?).to be(false)
    end
  end

  runners.each do |name, operations|
    it "preserves #{name}'s exact native operation set" do
      runner = Object.const_get(name, false)
      expect(runner.public_instance_methods(false).map(&:to_s).sort).to eq(operations)
    end
  end
end
