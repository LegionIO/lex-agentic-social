# frozen_string_literal: true

require 'legion/settings'
require 'legion/settings/helper'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Social
        extend Legion::Settings::Helper

        # Existing snapshots and replay markers must survive a policy reload.
        # Keep these format limits separate from the operator's working windows.
        CALIBRATION_HISTORY_CAPACITY = 50
        CONSENT_HISTORY_CAPACITY = 50
        REPLAY_WINDOW_SECONDS = 3600
        HYPOTHESIS_EVIDENCE_CAPACITY = 6
        FEEDBACK_BYTE_CAPACITY = 512
        ADVISORY_CAPACITY = 256
        APPROVAL_TIMEOUT_CEILING = 259_200
        PREDICTION_HISTORY_CAPACITY = 200

        # Operator windows may shrink without increasing the original retained
        # data or loosening the minimum council decision requirements.
        MIRROR_EVENT_CAPACITY = 500
        MIRROR_SIMULATION_CAPACITY = 300
        MODEL_CAPACITY = 100
        BELIEF_CAPACITY = 50
        DESIRE_CAPACITY = 20
        INTENTION_CAPACITY = 10
        GROUP_CAPACITY = 20
        RECIPROCITY_CAPACITY = 50
        PROPOSAL_LOAD_CAPACITY = 1000
        COUNCIL_SIZE_FLOOR = 3
        QUORUM_FLOOR = 0.66
        VOTING_WINDOW_CEILING = 86_400

        def self.default_settings(**)
          {
            initiative:      {
              min_relevance: 0.8, min_confidence: 0.35, settled_confidence: 0.85, min_evidence: 1,
              confirm_conflicts: true, confirm_single_inference: true,
              cooldown_days: { unrelated: 1, asked: 7, dismissed: 30, corrected: 30 }
            },
            calibration:     {
              max_feedback_bytes: FEEDBACK_BYTE_CAPACITY, ignored_phrases: [],
              feedback_strength: 0.35, delivered_confidence: 1.0, learning_rate: 0.1,
              suppression_threshold: 0.4, history_limit: CALIBRATION_HISTORY_CAPACITY, max_advisories: ADVISORY_CAPACITY,
              advisory_ttl_seconds: REPLAY_WINDOW_SECONDS,
              baseline_rate: 0.1, fast_latency_ratio: 0.8, slow_latency_ratio: 1.5,
              length_ratio: 0.5, min_confidence: 0.2,
              legacy_weights: { response_latency: 0.20, message_length: 0.15, direct_address: 0.15, continuation: 0.15 }
            },
            conflict:        { stale_timeout_seconds: 86_400, stale_check_interval_seconds: 3600 },
            moral_reasoning: moral_reasoning_defaults,
            consent:         {
              evaluation_enabled: false, evaluation_interval_seconds: 3600, min_actions: 10,
              promotion_threshold: 0.8, demotion_threshold: 0.5,
              cooldown_seconds: 86_400, approval_timeout_seconds: APPROVAL_TIMEOUT_CEILING, history_limit: CONSENT_HISTORY_CAPACITY
            },
            trust:           {
              initial_trust: 0.3, consider_threshold: 0.3, delegate_threshold: 0.7,
              decay_interval_seconds: 300, decay_rate: 0.005, reinforcement: 0.05, penalty: 0.15
            },
            attachment:      attachment_defaults,
            joint_attention: { decay_interval_seconds: 120 }, mentalizing: { decay_interval_seconds: 300 }, mirror_system: { decay_interval_seconds: 120 },
            mirror:          {
              max_events: MIRROR_EVENT_CAPACITY, max_simulations: MIRROR_SIMULATION_CAPACITY, history_limit: 20,
              default_resonance: 0.5, simulation_confidence: 0.5, resonance_boost: 0.1, resonance_decay: 0.03,
              decay_interval_seconds: 120, label_upper_bounds: { minimal: 0.2, low: 0.4, moderate: 0.6, high: 0.8 }
            },
            theory_of_mind:  theory_of_mind_defaults,
            governance:      {
              min_council_size: COUNCIL_SIZE_FLOOR, quorum_fraction: QUORUM_FLOOR,
              vote_timeout_seconds: VOTING_WINDOW_CEILING, vote_sweep_interval_seconds: 300,
              scan_interval_seconds: 86_400, proposal_load_limit: PROPOSAL_LOAD_CAPACITY
            },
            social_graph:    {
              max_groups: GROUP_CAPACITY, reciprocity_window: RECIPROCITY_CAPACITY,
              initial_reputation: 0.5, initial_cohesion: 0.5, reputation_alpha: 0.1, violation_penalty: 0.1,
              mesh_peer_weight: 0.1,
              reputation_weights: { reliability: 0.25, competence: 0.25, benevolence: 0.2, integrity: 0.15, influence: 0.15 },
              standing_thresholds: { exemplary: 0.8, respected: 0.6, neutral: 0.4, marginal: 0.2 },
              cohesion_thresholds: { tight: 0.7, moderate: 0.5, loose: 0.3 }
            }
          }
        end

        def self.moral_reasoning_defaults
          {
            default_weight: 0.5, default_sensitivity: 0.5, default_severity: 0.5,
            reinforcement_rate: 0.1, decay_rate: 0.01, unchosen_impact: 0.5,
            max_dilemmas: Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::MAX_DILEMMAS,
            max_principles: Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::MAX_PRINCIPLES,
            history_limit: Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::MAX_HISTORY,
            min_development_resolutions: 3, min_advancement_resolutions: 5, advancement_severity: 0.4
          }
        end

        def self.attachment_defaults
          {
            absence_gap_multiplier: 2.0, health_weights: { strength: 0.4, reciprocity: 0.3, consistency: 0.3 },
            frequency_saturation: 10, variance_min_observations: 3, variance_bucket_seconds: 3600,
            strength_alpha: 0.15,
            strength_weights: {
              frequency_score: 0.3, reciprocity_score: 0.25, prediction_accuracy: 0.2,
              direct_address_ratio: 0.15, channel_consistency: 0.1
            },
            base_separation_tolerance: 3, separation_tolerance_growth: { initial: 0, forming: 1, established: 2, deep: 4 },
            stage_thresholds: {
              forming:     { interactions: 10, strength: 0.3 },
              established: { interactions: 50, strength: 0.5 },
              deep:        { interactions: 200, strength: 0.7 }
            },
            style_thresholds: {
              anxious_frequency_variance: 0.4, anxious_reciprocity_imbalance: 0.3,
              avoidant_frequency: 0.2, avoidant_direct_address: 0.15
            }
          }
        end

        def self.theory_of_mind_defaults
          {
            prediction_alpha: 0.15, prediction_history: PREDICTION_HISTORY_CAPACITY, observation_confidence: 0.7,
            max_agent_models: MODEL_CAPACITY, max_beliefs_per_agent: BELIEF_CAPACITY,
            max_desires_per_agent: DESIRE_CAPACITY, max_intentions_per_agent: INTENTION_CAPACITY,
            belief_decay_rate: 0.01, confidence_threshold: 0.3, default_belief_confidence: 0.5,
            uncertainty_threshold: 0.5, recent_actions_limit: 5, critical_desires_for_stress: 2,
            intention_confidence_levels: { certain: 0.9, likely: 0.7, possible: 0.5, unlikely: 0.3, unknown: 0.1 },
            desire_priorities: { critical: 1.0, high: 0.75, medium: 0.5, low: 0.25, latent: 0.1 }
          }
        end

        private_class_method :moral_reasoning_defaults, :attachment_defaults, :theory_of_mind_defaults
      end
    end
  end
end

# GAIA also loads individual Social clients before extension discovery.
Legion::Settings.get.load_module_settings(extensions: { agentic: { social: Legion::Extensions::Agentic::Social.default_settings } })
