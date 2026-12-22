# frozen_string_literal: true

require 'legion/extensions/agentic/social/settings'

module Legion
  module Extensions
    module Agentic
      module Social
        module Helpers
          # Validation never reads, modifies or supplies settings.
          module SettingsValidation
            def self.initiative!(policy:, **)
              raise ArgumentError, 'initiative must be a hash' unless policy.is_a?(Hash)

              fractions!(values: policy, keys: %i[min_relevance min_confidence settled_confidence])
              raise ArgumentError, 'min_confidence must be below settled_confidence' unless policy[:min_confidence] < policy[:settled_confidence]

              count!(values: policy, key: :min_evidence, maximum: Legion::Extensions::Agentic::Social::HYPOTHESIS_EVIDENCE_CAPACITY)
              %i[confirm_conflicts confirm_single_inference].each do |key|
                raise ArgumentError, "#{key} must be boolean" unless policy[key].equal?(true) || policy[key].equal?(false)
              end
              days = policy[:cooldown_days]
              raise ArgumentError, 'cooldown_days must be a hash' unless days.is_a?(Hash)

              %i[unrelated asked dismissed corrected].each { |key| count!(values: days, key: key) }
              nil
            end

            def self.calibration!(policy:, **)
              raise ArgumentError, 'calibration must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :max_feedback_bytes, maximum: Legion::Extensions::Agentic::Social::FEEDBACK_BYTE_CAPACITY)
              count!(values: policy, key: :history_limit, maximum: Legion::Extensions::Agentic::Social::CALIBRATION_HISTORY_CAPACITY)
              count!(values: policy, key: :max_advisories, maximum: Legion::Extensions::Agentic::Social::ADVISORY_CAPACITY)
              count!(values: policy, key: :advisory_ttl_seconds, maximum: Legion::Extensions::Agentic::Social::REPLAY_WINDOW_SECONDS)
              fractions!(values: policy, keys: %i[feedback_strength delivered_confidence learning_rate suppression_threshold baseline_rate min_confidence])
              raise ArgumentError, 'feedback_strength must be positive' unless policy[:feedback_strength].positive?

              phrases = policy[:ignored_phrases]
              unless phrases.is_a?(Array) && phrases.all? { |text| phrase?(text: text) }
                raise ArgumentError, 'ignored_phrases must contain short, nonblank text'
              end

              validate_legacy!(policy: policy)
              nil
            end

            def self.conflict!(policy:, **)
              raise ArgumentError, 'conflict must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :stale_timeout_seconds)
              count!(values: policy, key: :stale_check_interval_seconds)
            end

            def self.moral_reasoning!(policy:, **)
              raise ArgumentError, 'moral_reasoning must be a hash' unless policy.is_a?(Hash)

              fractions!(values: policy, keys: %i[default_weight default_sensitivity default_severity reinforcement_rate decay_rate
                                                  unchosen_impact advancement_severity])
              bounds = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants
              raise ArgumentError, 'default_weight below weight floor' if policy[:default_weight] < bounds::WEIGHT_FLOOR

              count!(values: policy, key: :max_dilemmas, maximum: bounds::MAX_DILEMMAS)
              count!(values: policy, key: :max_principles, maximum: bounds::MAX_PRINCIPLES)
              count!(values: policy, key: :history_limit, maximum: bounds::MAX_HISTORY)
              count!(values: policy, key: :min_development_resolutions)
              count!(values: policy, key: :min_advancement_resolutions, minimum: policy[:min_development_resolutions])
            end

            def self.consent!(policy:, **)
              raise ArgumentError, 'consent must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :approval_timeout_seconds, maximum: Legion::Extensions::Agentic::Social::APPROVAL_TIMEOUT_CEILING)
              count!(values: policy, key: :history_limit, maximum: Legion::Extensions::Agentic::Social::CONSENT_HISTORY_CAPACITY)
              count!(values: policy, key: :cooldown_seconds)
              count!(values: policy, key: :min_actions)
              count!(values: policy, key: :evaluation_interval_seconds)
              fractions!(values: policy, keys: %i[promotion_threshold demotion_threshold])
              raise ArgumentError, 'demotion_threshold must be below promotion_threshold' unless policy[:demotion_threshold] < policy[:promotion_threshold]

              nil
            end

            def self.trust!(policy:, **)
              raise ArgumentError, 'trust must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :decay_interval_seconds)
              fractions!(values: policy, keys: %i[initial_trust consider_threshold delegate_threshold decay_rate reinforcement penalty])
              unless policy[:delegate_threshold] > [policy[:initial_trust], policy[:consider_threshold]].max
                raise ArgumentError, 'delegate_threshold must exceed initial_trust and consider_threshold'
              end

              nil
            end

            def self.attachment!(policy:, **)
              raise ArgumentError, 'attachment must be a hash' unless policy.is_a?(Hash)

              multiplier = policy[:absence_gap_multiplier]
              raise ArgumentError, 'absence_gap_multiplier must be finite and positive' unless positive?(value: multiplier)

              %i[frequency_saturation variance_min_observations variance_bucket_seconds].each { |key| count!(values: policy, key: key) }
              fractions!(values: policy, keys: [:strength_alpha])
              weights!(values: policy[:health_weights], keys: %i[strength reciprocity consistency])
              weights!(values: policy[:strength_weights],
                       keys:   %i[frequency_score reciprocity_score prediction_accuracy direct_address_ratio channel_consistency])
              fractions!(values: policy[:style_thresholds],
                         keys:   %i[anxious_frequency_variance anxious_reciprocity_imbalance avoidant_frequency
                                    avoidant_direct_address])
              validate_stages!(policy: policy)
            end

            def self.mirror!(policy:, **)
              raise ArgumentError, 'mirror must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :max_events, maximum: Legion::Extensions::Agentic::Social::MIRROR_EVENT_CAPACITY)
              count!(values: policy, key: :max_simulations, maximum: Legion::Extensions::Agentic::Social::MIRROR_SIMULATION_CAPACITY)
              count!(values: policy, key: :history_limit, maximum: Legion::Extensions::Agentic::Social::MIRROR_SIMULATION_CAPACITY)
              count!(values: policy, key: :decay_interval_seconds)
              fractions!(values: policy, keys: %i[default_resonance simulation_confidence resonance_boost resonance_decay])
              descending!(values: policy[:label_upper_bounds], keys: %i[high moderate low minimal])
            end

            def self.theory_of_mind!(policy:, **)
              raise ArgumentError, 'theory_of_mind must be a hash' unless policy.is_a?(Hash)

              fractions!(values: policy, keys: %i[prediction_alpha observation_confidence belief_decay_rate confidence_threshold
                                                  default_belief_confidence uncertainty_threshold])
              fractions!(values: policy[:desire_priorities], keys: %i[critical high medium low latent])
              fractions!(values: policy[:intention_confidence_levels], keys: %i[certain likely possible unlikely unknown])
              count!(values: policy, key: :prediction_history, maximum: Legion::Extensions::Agentic::Social::PREDICTION_HISTORY_CAPACITY)
              count!(values: policy, key: :max_agent_models, maximum: Legion::Extensions::Agentic::Social::MODEL_CAPACITY)
              count!(values: policy, key: :max_beliefs_per_agent, maximum: Legion::Extensions::Agentic::Social::BELIEF_CAPACITY)
              count!(values: policy, key: :max_desires_per_agent, maximum: Legion::Extensions::Agentic::Social::DESIRE_CAPACITY)
              count!(values: policy, key: :max_intentions_per_agent, maximum: Legion::Extensions::Agentic::Social::INTENTION_CAPACITY)
              count!(values: policy, key: :recent_actions_limit, maximum: Legion::Extensions::Agentic::Social::INTENTION_CAPACITY)
              count!(values: policy, key: :critical_desires_for_stress)
            end

            def self.governance!(policy:, **)
              raise ArgumentError, 'governance must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :min_council_size, minimum: Legion::Extensions::Agentic::Social::COUNCIL_SIZE_FLOOR)
              fractions!(values: policy, keys: [:quorum_fraction])
              raise ArgumentError, 'quorum_fraction below voting floor' if policy[:quorum_fraction] < Legion::Extensions::Agentic::Social::QUORUM_FLOOR

              count!(values: policy, key: :vote_timeout_seconds, maximum: Legion::Extensions::Agentic::Social::VOTING_WINDOW_CEILING)
              count!(values: policy, key: :proposal_load_limit, maximum: Legion::Extensions::Agentic::Social::PROPOSAL_LOAD_CAPACITY)
              count!(values: policy, key: :vote_sweep_interval_seconds)
              count!(values: policy, key: :scan_interval_seconds)
            end

            def self.social_graph!(policy:, **)
              raise ArgumentError, 'social_graph must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :max_groups, maximum: Legion::Extensions::Agentic::Social::GROUP_CAPACITY)
              count!(values: policy, key: :reciprocity_window, maximum: Legion::Extensions::Agentic::Social::RECIPROCITY_CAPACITY)
              fractions!(values: policy,
                         keys:   %i[initial_reputation initial_cohesion reputation_alpha violation_penalty partner_signal peer_signal
                                    mesh_peer_weight])
              weights!(values: policy[:reputation_weights], keys: %i[reliability competence benevolence integrity influence])
              descending!(values: policy[:standing_thresholds], keys: %i[exemplary respected neutral marginal])
              descending!(values: policy[:cohesion_thresholds], keys: %i[tight moderate loose])
            end

            def self.validate_stages!(policy:)
              count!(values: policy, key: :base_separation_tolerance, minimum: 0)
              growth = policy[:separation_tolerance_growth]
              thresholds = policy[:stage_thresholds]
              raise ArgumentError, 'invalid stage settings' unless growth.is_a?(Hash) && thresholds.is_a?(Hash)

              %i[initial forming established deep].each { |stage| count!(values: growth, key: stage, minimum: 0) }
              %i[forming established deep].each do |stage|
                fractions!(values: thresholds[stage], keys: [:strength])
                count!(values: thresholds[stage], key: :interactions)
              end
            end

            def self.weights!(values:, keys:)
              fractions!(values: values, keys: keys)
              raise ArgumentError, 'weights must sum to one' unless (values.keys - keys).empty? && (values.values.sum - 1).abs <= Float::EPSILON
            end

            def self.descending!(values:, keys:)
              fractions!(values: values, keys: keys)
              raise ArgumentError, 'thresholds must be strictly ordered' unless values.values_at(*keys).each_cons(2).all? { |a, b| a > b }
            end

            def self.validate_legacy!(policy:, **)
              fast = policy[:fast_latency_ratio]
              slow = policy[:slow_latency_ratio]
              unless positive?(value: fast) && positive?(value: slow) && fast < 1 && slow > 1
                raise ArgumentError, 'fast_latency_ratio and slow_latency_ratio must straddle one'
              end
              raise ArgumentError, 'length_ratio must be positive' unless positive?(value: policy[:length_ratio])

              fractions!(values: policy[:legacy_weights], keys: %i[response_latency message_length direct_address continuation])
            end

            def self.phrase?(text:, **)
              text.is_a?(String) && text.bytesize <= Legion::Extensions::Agentic::Social::FEEDBACK_BYTE_CAPACITY && text.valid_encoding? &&
                [Encoding::UTF_8, Encoding::US_ASCII].include?(text.encoding) && !text.strip.empty?
            end

            def self.positive?(value:, **)
              value.is_a?(Numeric) && value.real? && value.to_f.finite? && value.positive?
            end

            def self.fractions!(values:, keys:, **)
              raise ArgumentError, 'expected a hash of scores' unless values.is_a?(Hash)

              keys.each do |key|
                value = values[key]
                next if value.is_a?(Numeric) && value.real? && value.finite? && value.between?(0, 1)

                raise ArgumentError, "#{key} must be a finite fraction"
              end
            end

            def self.count!(values:, key:, minimum: 1, maximum: nil, **)
              value = values[key]
              return if value.is_a?(Integer) && value >= minimum && (!maximum || value <= maximum)

              raise ArgumentError, "#{key} must be an integer of at least #{minimum}#{" no greater than #{maximum}" if maximum}"
            end

            private_class_method :validate_stages!, :weights!, :descending!, :validate_legacy!, :phrase?, :positive?, :fractions!, :count!
          end
        end
      end
    end
  end
end
