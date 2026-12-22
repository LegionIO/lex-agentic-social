# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        # Evaluates one optional clarification inside the current reply. GAIA
        # owns the verified relationship, applied exposures and consent history.
        # This policy never stores the question, contacts anyone or grants tools.
        module Initiative
          extend Legion::Logging::Helper

          DAY = 86_400
          MAX_HISTORY = 128
          GLOBAL = %w[withdrawn re_enabled].freeze
          REFUSALS = %w[declined unwanted].freeze
          EVENTS = %w[withdrawn re_enabled declined unwanted asked dismissed corrected].freeze
          private_constant :DAY, :GLOBAL, :REFUSALS

          module_function

          def evaluate(agent_id: nil, identity: nil, hypothesis: nil, history: nil, enabled: false, now: nil, **)
            started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
            log.debug("Clarification enabled=#{enabled == true} history=#{history.is_a?(Array) ? history.length : :missing}")
            result = eligibility(agent_id: agent_id, identity: identity, hypothesis: hypothesis, history: history, enabled: enabled, now: now)
            elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
            message = "Clarification eligible=#{result[:eligible]} reason=#{result[:reason]} duration_ms=#{elapsed_ms.round(3)}"
            if result[:reason] == :invalid
              log.warn(message)
            else
              log.info(message)
            end
            result
          end

          def eligibility(agent_id:, identity:, hypothesis:, history:, enabled:, now:, **)
            return decision(reason: :disabled) unless enabled == true
            return decision(reason: :invalid) unless valid_agent?(value: agent_id) && digest?(value: identity)
            return decision(reason: :invalid) unless valid_history?(history: history, now: now)
            return decision(reason: :withdrawn) if withdrawn?(history: history)
            return decision(reason: :invalid) unless valid_hypothesis?(row: hypothesis)

            policy = Legion::Extensions::Agentic::Social.settings[:initiative]
            Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.initiative!(policy: policy)
            delay = cooldown(history: history, hypothesis: hypothesis, now: now, days: policy[:cooldown_days])
            return delay if delay
            return decision(reason: :irrelevant) if hypothesis[:relevance] < policy[:min_relevance]
            if hypothesis[:evidence_count] < policy[:min_evidence] || hypothesis[:confidence] < policy[:min_confidence]
              return decision(reason: :insufficient_evidence)
            end
            return decision(reason: :not_uncertain) unless uncertain?(row: hypothesis, policy: policy)

            decision(reason: :confirm)
          end
          private_class_method :eligibility

          def valid_history?(history:, now:, **)
            return false unless nonnegative?(value: now) && history.is_a?(Array) && history.size <= MAX_HISTORY

            history.all? do |row|
              next false unless row.is_a?(Hash) && (row.keys - %i[id domain event at]).empty?
              next false unless nonnegative?(value: row[:at]) && row[:at] <= now

              event = row[:event].to_s
              next true if GLOBAL.include?(event) && row[:id].nil? && row[:domain].nil?

              EVENTS.include?(event) && digest?(value: row[:id]) && digest?(value: row[:domain])
            end
          end

          def valid_agent?(value:, **)
            value.is_a?(String) && value.valid_encoding? && value.bytesize.between?(1, 512) &&
              (value.encoding == Encoding::UTF_8 || value.ascii_only?) &&
              !value.strip.empty? && !%w[anonymous default unknown].include?(value.strip.downcase)
          end

          def nonnegative?(value:, **)
            (value.is_a?(Integer) || value.is_a?(Float)) && value.finite? && value >= 0
          end

          def digest?(value:, **)
            value.is_a?(String) && value.bytesize == 64 && value.ascii_only? && value.match?(/\A[0-9a-f]{64}\z/)
          end

          def valid_hypothesis?(row:, **)
            return false unless row.is_a?(Hash) && digest?(value: row[:id]) && digest?(value: row[:domain])
            return false unless %i[relevance confidence].all? { |key| nonnegative?(value: row[key]) && row[key] <= 1.0 }
            return false unless %w[explicit inferred].include?(row[:source].to_s)

            valid_reason?(row: row) && valid_evidence?(row: row)
          end

          def valid_reason?(row:, **)
            return true if %w[conflicting_values needs_confirmation].include?(row[:reason].to_s)
            return false unless row[:reason].to_s == 'reference_choice' && %w[need opportunity].include?(row[:kind])

            row[:supported] == true && row[:unresolved] == true && row[:evidence_ids].is_a?(Array) && row[:evidence_ids].any?
          end

          def valid_evidence?(row:, **)
            maximum = Legion::Extensions::Agentic::Social::HYPOTHESIS_EVIDENCE_CAPACITY
            return false unless row[:evidence_count].is_a?(Integer) && row[:evidence_count].between?(0, maximum)
            return true unless row.key?(:evidence_ids)

            ids = row[:evidence_ids]
            ids.is_a?(Array) && ids.size == row[:evidence_count] && ids.uniq.size == ids.size && ids.all? { |item| digest?(value: item) }
          end

          def uncertain?(row:, policy:, **)
            # The human need is established. Only the choice of whether to
            # consult an already authorized reference is still open.
            return true if row[:reason].to_s == 'reference_choice'
            return true if policy[:confirm_conflicts] && row[:reason].to_s == 'conflicting_values'

            if policy[:confirm_single_inference] && row[:reason].to_s == 'needs_confirmation' && row[:source].to_s == 'inferred' && (row[:evidence_count] == 1)
              return true
            end

            row[:confidence] < policy[:settled_confidence]
          end

          def withdrawn?(history:, **)
            withdrawn = history.filter_map { |event| event[:at] if event[:event].to_s == 'withdrawn' }.max
            return false unless withdrawn

            history.none? { |event| event[:event].to_s == 're_enabled' && event[:at] > withdrawn }
          end

          def cooldown(history:, hypothesis:, now:, days:, **)
            delays = history.filter_map do |event|
              name = event[:event].to_s
              next if GLOBAL.include?(name)

              related = event[:id] == hypothesis[:id] || event[:domain] == hypothesis[:domain]
              return decision(reason: :declined) if related && REFUSALS.include?(name)

              seconds = days.fetch(related ? name.to_sym : :unrelated) * DAY
              deadline = (event[:at] + seconds).ceil
              next unless deadline > now

              reason = related && name != 'asked' ? name.to_sym : :recent
              decision(reason: reason, retry_at: deadline)
            end
            delays.max_by { |delay| [delay[:retry_at], delay[:reason].to_s] }
          end

          def decision(reason:, retry_at: nil, **)
            { eligible: reason == :confirm, reason: reason, retry_at: retry_at }
          end

          private_class_method :valid_agent?, :nonnegative?, :digest?, :valid_hypothesis?, :valid_reason?, :valid_evidence?, :uncertain?,
                               :withdrawn?, :cooldown, :decision
        end
      end
    end
  end
end
