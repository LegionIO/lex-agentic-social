# frozen_string_literal: true

require 'legion/settings'
require 'legion/settings/helper'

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

        def self.default_settings(**)
          {
            initiative:     {
              min_relevance: 0.8, min_confidence: 0.35, settled_confidence: 0.85, min_evidence: 1,
              confirm_conflicts: true, confirm_single_inference: true,
              cooldown_days: { unrelated: 1, asked: 7, dismissed: 30, corrected: 30 }
            },
            calibration:    {
              max_feedback_bytes: FEEDBACK_BYTE_CAPACITY, ignored_phrases: [],
              feedback_strength: 0.35, delivered_confidence: 1.0, learning_rate: 0.1,
              suppression_threshold: 0.4, history_limit: CALIBRATION_HISTORY_CAPACITY, max_advisories: ADVISORY_CAPACITY,
              advisory_ttl_seconds: REPLAY_WINDOW_SECONDS,
              baseline_rate: 0.1, fast_latency_ratio: 0.8, slow_latency_ratio: 1.5,
              length_ratio: 0.5, min_confidence: 0.2,
              legacy_weights: { response_latency: 0.20, message_length: 0.15, direct_address: 0.15, continuation: 0.15 }
            },
            consent:        {
              min_actions: 10, promotion_threshold: 0.8, demotion_threshold: 0.5,
              cooldown_seconds: 86_400, approval_timeout_seconds: APPROVAL_TIMEOUT_CEILING, history_limit: CONSENT_HISTORY_CAPACITY
            },
            trust:          {
              initial_trust: 0.3, consider_threshold: 0.3, delegate_threshold: 0.7,
              decay_rate: 0.005, reinforcement: 0.05, penalty: 0.15
            },
            attachment:     {
              absence_gap_multiplier: 2.0, health_weights: { strength: 0.4, reciprocity: 0.3, consistency: 0.3 }
            },
            theory_of_mind: { prediction_alpha: 0.15, prediction_history: PREDICTION_HISTORY_CAPACITY, observation_confidence: 0.7 }
          }
        end
      end
    end
  end
end

# GAIA also loads individual Social clients before extension discovery.
Legion::Settings.get.load_module_settings(extensions: { agentic: { social: Legion::Extensions::Agentic::Social.default_settings } })
