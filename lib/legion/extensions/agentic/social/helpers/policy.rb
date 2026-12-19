# frozen_string_literal: true

require 'legion/settings'
require 'legion/settings/helper'
require 'legion/settings/deep_merge'
require 'legion/extensions/agentic/social/settings'

module Legion
  module Extensions
    module Agentic
      module Social
        module Helpers
          # Validate one operation's settings before it mutates any state.
          # The Helpers namespace resolves to extensions.agentic.social even
          # when the standalone client runs before the host installs defaults.
          module Policy
            extend Legion::Settings::Helper

            def self.initiative(**)
              policy = section(name: :initiative)
              fractions!(values: policy, keys: %i[min_relevance min_confidence settled_confidence])
              raise ArgumentError, 'min_confidence must be below settled_confidence' unless policy[:min_confidence] < policy[:settled_confidence]

              count!(values: policy, key: :min_evidence, maximum: Legion::Extensions::Agentic::Social::HYPOTHESIS_EVIDENCE_CAPACITY)
              %i[confirm_conflicts confirm_single_inference].each do |key|
                raise ArgumentError, "#{key} must be boolean" unless policy[key].equal?(true) || policy[key].equal?(false)
              end
              days = policy[:cooldown_days]
              raise ArgumentError, 'cooldown_days must be a hash' unless days.is_a?(Hash)

              %i[unrelated asked dismissed corrected].each { |key| count!(values: days, key: key) }
              policy
            end

            def self.calibration(**)
              policy = section(name: :calibration)
              limits = Legion::Extensions::Agentic::Social.default_settings[:calibration]
              %i[max_feedback_bytes history_limit max_advisories advisory_ttl_seconds].each do |key|
                count!(values: policy, key: key, maximum: limits[key])
              end
              fractions!(values: policy, keys: %i[feedback_strength delivered_confidence learning_rate suppression_threshold baseline_rate min_confidence])
              raise ArgumentError, 'feedback_strength must be positive' unless policy[:feedback_strength].positive?

              phrases = policy[:ignored_phrases]
              unless phrases.is_a?(Array) && phrases.all? { |text| phrase?(text: text, limit: limits[:max_feedback_bytes]) }
                raise ArgumentError, 'ignored_phrases must contain short, nonblank text'
              end

              policy[:ignored_phrases] = phrases.map(&:dup)
              validate_legacy!(policy: policy)
              policy
            end

            def self.consent(**)
              policy = section(name: :consent)
              limits = Legion::Extensions::Agentic::Social.default_settings[:consent]
              count!(values: policy, key: :approval_timeout_seconds, maximum: limits[:approval_timeout_seconds])
              count!(values: policy, key: :history_limit, maximum: limits[:history_limit])
              count!(values: policy, key: :cooldown_seconds)
              count!(values: policy, key: :min_actions)
              fractions!(values: policy, keys: %i[promotion_threshold demotion_threshold])
              raise ArgumentError, 'demotion_threshold must be below promotion_threshold' unless policy[:demotion_threshold] < policy[:promotion_threshold]

              policy
            end

            def self.trust(**)
              policy = section(name: :trust)
              fractions!(values: policy, keys: %i[initial_trust consider_threshold delegate_threshold decay_rate reinforcement penalty])
              unless policy[:delegate_threshold] > [policy[:initial_trust], policy[:consider_threshold]].max
                raise ArgumentError, 'delegate_threshold must exceed initial_trust and consider_threshold'
              end

              policy
            end

            def self.attachment(**)
              policy = section(name: :attachment)
              multiplier = policy[:absence_gap_multiplier]
              raise ArgumentError, 'absence_gap_multiplier must be finite and positive' unless positive?(value: multiplier)

              weights = policy[:health_weights]
              keys = %i[strength reciprocity consistency]
              fractions!(values: weights, keys: keys)
              raise ArgumentError, 'health_weights must sum to one' unless (weights.values_at(*keys).sum - 1).abs <= Float::EPSILON

              policy
            end

            def self.theory_of_mind(**)
              policy = section(name: :theory_of_mind)
              fractions!(values: policy, keys: %i[prediction_alpha observation_confidence])
              count!(values: policy, key: :prediction_history, maximum: Legion::Extensions::Agentic::Social.default_settings[:theory_of_mind][:prediction_history])
              policy
            end

            def self.section(name:, **)
              root = settings
              raise ArgumentError, 'extensions.agentic.social must be a hash' unless root.is_a?(Hash)

              overrides = root.fetch(name, {})
              raise ArgumentError, "#{name} must be a hash" unless overrides.is_a?(Hash)

              defaults = Legion::Extensions::Agentic::Social.default_settings.fetch(name)
              Legion::Settings::DeepMerge.merge_defaults(defaults: defaults, settings: overrides)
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

            def self.phrase?(text:, limit:, **)
              text.is_a?(String) && text.bytesize <= limit && text.valid_encoding? &&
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

            private_class_method :section, :validate_legacy!, :phrase?, :positive?, :fractions!, :count!
          end
        end
      end
    end
  end
end
