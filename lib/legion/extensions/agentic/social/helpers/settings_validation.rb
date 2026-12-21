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

            def self.consent!(policy:, **)
              raise ArgumentError, 'consent must be a hash' unless policy.is_a?(Hash)

              count!(values: policy, key: :approval_timeout_seconds, maximum: Legion::Extensions::Agentic::Social::APPROVAL_TIMEOUT_CEILING)
              count!(values: policy, key: :history_limit, maximum: Legion::Extensions::Agentic::Social::CONSENT_HISTORY_CAPACITY)
              count!(values: policy, key: :cooldown_seconds)
              count!(values: policy, key: :min_actions)
              fractions!(values: policy, keys: %i[promotion_threshold demotion_threshold])
              raise ArgumentError, 'demotion_threshold must be below promotion_threshold' unless policy[:demotion_threshold] < policy[:promotion_threshold]

              nil
            end

            def self.trust!(policy:, **)
              raise ArgumentError, 'trust must be a hash' unless policy.is_a?(Hash)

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

              weights = policy[:health_weights]
              keys = %i[strength reciprocity consistency]
              fractions!(values: weights, keys: keys)
              raise ArgumentError, 'health_weights must sum to one' unless (weights.values_at(*keys).sum - 1).abs <= Float::EPSILON

              nil
            end

            def self.theory_of_mind!(policy:, **)
              raise ArgumentError, 'theory_of_mind must be a hash' unless policy.is_a?(Hash)

              fractions!(values: policy, keys: %i[prediction_alpha observation_confidence])
              count!(values: policy, key: :prediction_history, maximum: Legion::Extensions::Agentic::Social::PREDICTION_HISTORY_CAPACITY)
              nil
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

            def self.count!(values:, key:, maximum: nil, **)
              value = values[key]
              return if value.is_a?(Integer) && value.positive? && (!maximum || value <= maximum)

              raise ArgumentError, "#{key} must be a positive integer#{" no greater than #{maximum}" if maximum}"
            end

            private_class_method :validate_legacy!, :phrase?, :positive?, :fractions!, :count!
          end
        end
      end
    end
  end
end
