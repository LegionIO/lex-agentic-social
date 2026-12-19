# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Social
        # Evaluates one optional clarification inside the current reply. GAIA
        # owns the verified relationship, applied exposures and consent history.
        # This policy never stores the question, contacts anyone or grants tools.
        module Initiative
          DAY = 86_400
          MAX_HISTORY = 128
          GLOBAL = %w[withdrawn re_enabled].freeze
          REFUSALS = %w[declined unwanted].freeze
          SUPPRESSION_DAYS = { 'asked' => 7, 'dismissed' => 30, 'corrected' => 30 }.freeze
          EVENTS = %w[withdrawn re_enabled declined unwanted asked dismissed corrected].freeze
          private_constant :DAY, :GLOBAL, :REFUSALS, :SUPPRESSION_DAYS

          module_function

          def evaluate(agent_id: nil, identity: nil, hypothesis: nil, history: nil, enabled: false, now: nil, **)
            return decision(reason: :disabled) unless enabled == true
            return decision(reason: :invalid) unless valid_agent?(value: agent_id) && digest?(value: identity)
            return decision(reason: :invalid) unless valid_history?(history: history, now: now)
            return decision(reason: :withdrawn) if withdrawn?(history: history)
            return decision(reason: :invalid) unless valid_hypothesis?(row: hypothesis)

            delay = cooldown(history: history, hypothesis: hypothesis, now: now)
            return delay if delay
            return decision(reason: :irrelevant) if hypothesis[:relevance] < 0.8
            return decision(reason: :insufficient_evidence) if hypothesis[:evidence_count].zero? || hypothesis[:confidence] < 0.35
            return decision(reason: :not_uncertain) unless uncertain?(row: hypothesis)

            decision(reason: :confirm)
          end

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
            return false unless %w[conflicting_values needs_confirmation].include?(row[:reason].to_s)

            valid_evidence?(row: row)
          end

          def valid_evidence?(row:, **)
            return false unless row[:evidence_count].is_a?(Integer) && row[:evidence_count].between?(0, 6)
            return true unless row.key?(:evidence_ids)

            ids = row[:evidence_ids]
            ids.is_a?(Array) && ids.size == row[:evidence_count] && ids.uniq.size == ids.size && ids.all? { |item| digest?(value: item) }
          end

          def uncertain?(row:, **)
            return true if row[:reason].to_s == 'conflicting_values'
            return true if row[:reason].to_s == 'needs_confirmation' && row[:source].to_s == 'inferred' && row[:evidence_count] == 1

            row[:confidence] < 0.85
          end

          def withdrawn?(history:, **)
            withdrawn = history.filter_map { |event| event[:at] if event[:event].to_s == 'withdrawn' }.max
            return false unless withdrawn

            history.none? { |event| event[:event].to_s == 're_enabled' && event[:at] > withdrawn }
          end

          def cooldown(history:, hypothesis:, now:, **)
            delays = history.filter_map do |event|
              name = event[:event].to_s
              next if GLOBAL.include?(name)

              related = event[:id] == hypothesis[:id] || event[:domain] == hypothesis[:domain]
              return decision(reason: :declined) if related && REFUSALS.include?(name)

              seconds = related ? SUPPRESSION_DAYS.fetch(name) * DAY : DAY
              deadline = (event[:at] + seconds).ceil
              next unless deadline > now

              reason = seconds > DAY && name != 'asked' ? name.to_sym : :recent
              decision(reason: reason, retry_at: deadline)
            end
            delays.max_by { |delay| [delay[:retry_at], delay[:reason].to_s] }
          end

          def decision(reason:, retry_at: nil, **)
            { eligible: reason == :confirm, reason: reason, retry_at: retry_at }
          end

          private_class_method :valid_agent?, :nonnegative?, :digest?, :valid_hypothesis?, :valid_evidence?, :uncertain?,
                               :withdrawn?, :cooldown, :decision
        end
      end
    end
  end
end
