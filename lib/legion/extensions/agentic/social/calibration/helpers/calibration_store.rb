# frozen_string_literal: true

require 'digest/sha2'
require 'time'
require 'timeout'
require 'sequel'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/calibration/helpers/constants'
require 'legion/extensions/agentic/social/calibration/feedback'
require 'legion/extensions/agentic/social/calibration/helpers/receipts'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Helpers
            class CalibrationStore
              include Legion::Logging::Helper

              EVENT_SCORES = %w[reaction_score confidence old_weight new_weight].freeze
              EVENT_FIELDS = %w[reaction_score confidence old_weight new_weight delta timestamp].freeze
              private_constant :EVENT_SCORES, :EVENT_FIELDS

              def initialize(identity: nil, agent_id: nil, **)
                @identity = identity.to_s.dup.freeze unless identity.nil?
                @agent_id = agent_id.to_s.dup.freeze unless agent_id.nil?
                raise ArgumentError, 'missing owner' if (@identity || @agent_id) && @identity.to_s.strip.empty?
                raise ArgumentError, 'missing agent' if @agent_id&.strip&.empty?

                @scope = @identity && Digest::SHA256.hexdigest(Legion::JSON.dump([@agent_id, @identity]))
                @receipts = Legion::Extensions::Agentic::Social::Calibration::Helpers::Receipts.new(identity: @identity, agent_id: @agent_id)
                @weights = Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::ADVISORY_TYPES.to_h do |type|
                  [type.to_s, Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::NEUTRAL_SCORE]
                end
                @history = {}
                @claims = []
                @partner_baselines = { 'avg_latency' => nil, 'avg_length' => nil }
                @dirty = false
                @mutex = Mutex.new
              end

              def dirty?(**)
                @mutex.synchronize { @dirty }
              end

              def mark_clean!(**)
                @mutex.synchronize { @dirty = false }
                self
              end

              # A registry caller can retain a store after another thread removes
              # that scope. Late feedback must not revive or flush the old state.
              def erase!(**)
                @mutex.synchronize do
                  @receipts = nil
                  @weights.transform_values! { Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::NEUTRAL_SCORE }
                  @history.clear
                  @claims.clear
                  @partner_baselines.transform_values! { nil }
                  @dirty = false
                end
                true
              end

              def record_advisory(advisory_id:, advisory_types:, applied: nil, identity: @identity, agent_id: @agent_id, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                return false if @identity && identity&.to_s != @identity
                return false unless agent_id&.to_s == @agent_id

                @mutex.synchronize do
                  return false unless @receipts

                  @receipts.record(advisory_id: advisory_id, advisory_types: advisory_types, applied: applied, identity: identity)
                end
              end

              def evaluate_reaction(observation:, legacy_only: false, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                return unless observation.is_a?(Hash)

                feedback = Legion::Extensions::Agentic::Social::Calibration.feedback(**observation)
                @mutex.synchronize do
                  receipt = @receipts&.match(observation: observation, legacy_only: legacy_only)
                  return unless receipt

                  legacy = receipt[:legacy]
                  if feedback == :neutral && !(legacy && Legion::Extensions::Agentic::Social::Calibration::Feedback.direct_turn?(**observation))
                    neutral = Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::NEUTRAL_SCORE
                    return { success: true, skipped: :neutral_feedback, reaction_score: neutral, deltas: [] }
                  end

                  policy = Legion::Extensions::Agentic::Social.settings[:calibration]
                  Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
                  score = reaction_score(feedback: feedback, observation: observation, policy: policy)
                  confidence = legacy ? legacy_confidence(observation: observation, policy: policy) : policy[:delivered_confidence]
                  deltas = receipt[:types].map do |type|
                    apply_delta(type: type, reaction_score: score, confidence: confidence, policy: policy)
                  end
                  applied = receipt[:applied]
                  @receipts.consume!(receipt: receipt, feedback_id: observation[:feedback_id])
                  @dirty = true
                  { success: true, deltas: deltas, feedback: feedback, reaction_score: score, applied: applied }
                end
              end

              def apply_claimed_feedback(receipt_id:, sequence:, advisory_types:, feedback:, applied:, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                return { success: false, reason: :invalid_claim } unless valid_claim?(receipt_id: receipt_id, sequence: sequence,
                                                                                      feedback: feedback, applied: applied)

                types = Array(advisory_types).map(&:to_s).uniq.sort
                digest = claim_digest(applied: applied, types: types, feedback: feedback)
                @mutex.synchronize do
                  return { success: false, reason: :erased } unless @receipts

                  prior = @claims.find { |row| row[:id] == receipt_id }
                  if prior
                    return { success: false, reason: :receipt_conflict } unless prior[:sequence] == sequence && prior[:digest] == digest

                    return { success: true, replayed: true, reaction_score: prior[:score], receipt_id: receipt_id }
                  end
                  # The host journal orders claims within an agent and owner.
                  # An evicted result is never permission to credit it again.
                  return { success: false, reason: :stale_claim } if @claims.any? && @claims.last[:sequence] >= sequence

                  score = score_claim(applied: applied, types: types, feedback: feedback)
                  return { success: false, reason: :unmatched_claim } unless score

                  @claims << { id: receipt_id.dup.freeze, sequence: sequence, digest: digest, score: score }.freeze
                  @claims.shift if @claims.size > Legion::Extensions::Agentic::Social::ADVISORY_CAPACITY
                  @dirty = true
                  { success: true, replayed: false, reaction_score: score, receipt_id: receipt_id }
                end
              end

              def calibration_weights(**)
                @mutex.synchronize { @weights.dup }
              end

              alias weights calibration_weights

              def history(**)
                @mutex.synchronize { @history.transform_values(&:dup) }
              end

              def detect_explicit_feedback(content:, **metadata)
                Legion::Extensions::Agentic::Social::Calibration.feedback(content: content, **metadata)
              end

              # Only legacy receipts use cadence as evidence. Agent-scoped
              # receipts and delivered adjustments require explicit feedback.
              def update_baseline(latency:, length:, **)
                @mutex.synchronize do
                  return unless @receipts

                  policy = Legion::Extensions::Agentic::Social.settings[:calibration]
                  Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
                  rate = policy[:baseline_rate]
                  { 'avg_latency' => latency, 'avg_length' => length }.each do |key, value|
                    next unless measurement?(value: value)

                    previous = @partner_baselines[key]
                    @partner_baselines[key] = previous ? (previous * (1.0 - rate)) + (value.to_f * rate) : value.to_f
                  end
                end
              end

              def to_apollo_entries(**)
                log.debug("[calibration] action=#{__method__} phase=start")
                @mutex.synchronize do
                  return [] unless @receipts

                  limit = Legion::Extensions::Agentic::Social::CALIBRATION_HISTORY_CAPACITY
                  snapshot = { weights: @weights, baselines: @partner_baselines, updated_at: Time.now.utc.iso8601 }
                  if @claims.any?
                    snapshot[:claims] = @claims
                    snapshot[:history] = @history
                  end
                  entries = [entry(tags: Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::WEIGHTS_TAGS + ['partner'],
                                   data: snapshot)]
                  @history.each do |type, events|
                    entries << entry(tags: Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::HISTORY_TAG_PREFIX + [type],
                                     data: { advisory_type: type, events: events.last(limit), current_weight: @weights[type] })
                  end
                  entries
                end
              end

              def from_apollo(store:, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                tags = Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::WEIGHTS_TAGS + scope_tags
                result = store.query(text: 'bond calibration weights', tags: tags)
                return false unless result[:success] && result[:results]&.any?

                restore!(snapshot: Legion::JSON.load(result[:results].first[:content]))
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Invalid calibration data')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :decode_calibration)
                false
              rescue IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                error = IOError.new('Unable to restore private calibration')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_calibration, source_class: e.class.name)
                false
              end

              # GAIA supplies already scoped rows. Validate the complete snapshot
              # before installing any part, keeping in-flight receipts intact.
              def restore!(snapshot:, history: nil, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                @mutex.synchronize do
                  return false unless @receipts && valid_snapshot?(snapshot)
                  return false unless history.nil? || valid_history?(history: history)

                  claims = restored_claims(snapshot: snapshot)
                  return false unless claims

                  if claims.any?
                    history = snapshot_history(snapshot: snapshot)
                    return false unless valid_history?(history: history)
                  end

                  @claims = claims
                  @weights.merge!(snapshot[:weights].transform_keys(&:to_s))
                  @partner_baselines.merge!(snapshot[:baselines].transform_keys(&:to_s)) if snapshot[:baselines]
                  @history = restored_history(history: history) if history
                  true
                end
              end

              def restored_claims(snapshot:)
                claims = snapshot.fetch(:claims, [])
                return unless valid_claims?(claims: claims)
                return if @claims.any? && (claims.empty? || claims.last[:sequence] < @claims.last[:sequence])
                return if conflicting_claims?(claims: claims)

                claims.map do |row|
                  row.transform_values { |item| item.is_a?(String) ? item.dup.freeze : item }.freeze
                end
              end

              def conflicting_claims?(claims:)
                return false if @claims.empty?

                by_id = @claims.to_h { |row| [row[:id], row] }
                by_sequence = @claims.to_h { |row| [row[:sequence], row] }
                claims.any? do |incoming|
                  installed = by_id[incoming[:id]] || by_sequence[incoming[:sequence]]
                  installed && (installed[:id] != incoming[:id] || installed[:sequence] != incoming[:sequence] ||
                                installed[:digest] != incoming[:digest] || installed[:score] != incoming[:score])
                end
              end

              def restored_history(history:)
                history.transform_values do |events|
                  events.map { |event| event.merge('timestamp' => event.fetch('timestamp').dup.freeze).freeze }
                end
              end

              def valid_claim?(receipt_id:, sequence:, feedback:, applied:)
                return false unless @scope && @agent_id && applied.is_a?(Hash) && applied[:identity] == @identity
                return false unless applied[:status] == 'claimed' && applied[:feedback_id].is_a?(String) && !applied[:feedback_id].strip.empty?
                return false unless %w[positive negative correction].include?(feedback.to_s)

                digest?(value: receipt_id) && sequence.is_a?(Integer) && sequence.positive?
              end

              def claim_digest(applied:, types:, feedback:)
                fields = Legion::Extensions::Agentic::Social::Calibration::Helpers::Receipts::RECEIPT_FIELDS
                values = applied.values_at(*fields, :feedback_id, :context_key, :dialogue_scope)
                Digest::SHA256.hexdigest(Legion::JSON.dump([@scope, values, types, feedback.to_s])).freeze
              end

              def score_claim(applied:, types:, feedback:)
                accepted = @receipts.record(advisory_id: applied[:advisory_id], advisory_types: types, applied: applied)
                return unless accepted

                observation = applied.slice(:advisory_id, :feedback_id, :conversation_id, :exchange_id, :response_id)
                                     .merge(identity: @identity, agent_id: @agent_id)
                receipt = @receipts.match(observation: observation)
                unless receipt
                  @receipts.drop(advisory_id: applied[:advisory_id])
                  return
                end

                policy = Legion::Extensions::Agentic::Social.settings[:calibration]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
                score = reaction_score(feedback: feedback.to_sym, observation: observation, policy: policy)
                receipt[:types].each do |type|
                  apply_delta(type: type, reaction_score: score, confidence: policy[:delivered_confidence], policy: policy)
                end
                @receipts.consume!(receipt: receipt, feedback_id: applied[:feedback_id])
                score
              end

              def digest?(value:)
                value.is_a?(String) && value.ascii_only? && value.match?(/\A[0-9a-f]{64}\z/)
              end

              def valid_claims?(claims:)
                return false unless claims.is_a?(Array) && claims.size <= Legion::Extensions::Agentic::Social::ADVISORY_CAPACITY

                previous = 0
                claims.all? do |row|
                  next false unless row.is_a?(Hash) && (row.keys - %i[digest id score sequence]).empty?
                  next false unless digest?(value: row[:id]) && digest?(value: row[:digest])
                  next false unless row[:sequence].is_a?(Integer) && row[:sequence] > previous

                  previous = row[:sequence]
                  row[:score].is_a?(Numeric) && row[:score].real? && row[:score].finite? && row[:score].between?(0, 1)
                end && claims.uniq { |row| row[:id] }.size == claims.size
              end

              def snapshot_history(snapshot:)
                history = snapshot[:history]
                return unless history.is_a?(Hash) && history.values.all? { |events| events.is_a?(Array) && events.all?(Hash) }

                history.transform_keys(&:to_s).transform_values { |events| events.map { |event| event.transform_keys(&:to_s) } }
              end

              def reaction_score(feedback:, observation:, policy:, **)
                strength = policy[:feedback_strength]
                return (1.0 + strength) / 2.0 if feedback == :positive
                return (1.0 - strength) / 2.0 unless feedback == :neutral

                legacy_score(observation: observation, policy: policy)
              end

              # Preserve the pre-delivery scoring contract against the previous
              # baseline. The matching receipt, never the caller, selects it.
              def legacy_score(observation:, policy:, **)
                weights = policy[:legacy_weights]
                score = 0.0
                latency = @partner_baselines['avg_latency']
                if latency&.positive? && measurement?(value: observation[:latency])
                  ratio = observation[:latency].to_f / latency
                  score += weights[:response_latency] if ratio < policy[:fast_latency_ratio]
                  score -= weights[:response_latency] if ratio > policy[:slow_latency_ratio]
                end

                length = @partner_baselines['avg_length']
                if length && measurement?(value: observation[:content_length])
                  ratio = observation[:content_length].to_f / [length, 1].max
                  score += weights[:message_length] if ratio > policy[:length_ratio]
                  score -= weights[:message_length] if ratio < policy[:length_ratio]
                end
                score += weights[:direct_address] if observation[:direct_address] == true
                score += weights[:continuation] if observation[:continuation] == true
                score -= weights[:continuation] if observation[:continuation] == false
                ((score + 1.0) / 2.0).clamp(0.0, 1.0)
              end

              def legacy_confidence(observation:, policy:, **)
                signals = 0
                signals += 1 unless observation[:content].to_s.empty?
                signals += 1 if measurement?(value: observation[:latency])
                signals += 1 if measurement?(value: observation[:content_length])
                signals += 1 if observation.key?(:direct_address)
                (signals / 4.0).clamp(policy[:min_confidence], 1.0)
              end

              def measurement?(value:)
                value.is_a?(Numeric) && value.real? && value.to_f.finite? && value >= 0
              end

              def scope_tags
                @scope ? ["cal:#{@scope[0, 60]}"] : []
              end

              def entry(tags:, data:)
                { content: Legion::JSON.dump(data.merge(calibration_scope: @scope).compact), tags: tags + scope_tags,
                  source_channel: 'gaia', access_scope: 'private', identity_principal_id: nil }
              end

              def valid_snapshot?(parsed)
                return false unless parsed.is_a?(Hash) && parsed[:calibration_scope] == @scope
                return false if parsed[:identity] && parsed[:identity].to_s != @identity
                return false unless parsed[:weights].is_a?(Hash) && !parsed[:weights].empty?
                return false unless parsed[:weights].all? do |type, score|
                  Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants.advisory_type?(type: type) &&
                  score.is_a?(Numeric) && score.real? && score.finite? && score.between?(0.0, 1.0)
                end

                valid_baselines?(parsed[:baselines])
              end

              def valid_history?(history:)
                return false unless history.is_a?(Hash)

                history.all? do |type, events|
                  next false unless @weights.key?(type) && events.is_a?(Array)
                  next false if events.size > Legion::Extensions::Agentic::Social::CALIBRATION_HISTORY_CAPACITY

                  events.all? { |event| valid_event?(event: event) }
                end
              end

              def valid_event?(event:)
                return false unless event.is_a?(Hash) && (event.keys - EVENT_FIELDS).empty?
                return false unless event['timestamp'].is_a?(String) && event['timestamp'].ascii_only? &&
                                    event['timestamp'].match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)

                delta = event['delta']
                return false unless delta.is_a?(Numeric) && delta.real? && delta.finite? && delta.between?(-1, 1)

                EVENT_SCORES.all? do |key|
                  value = event[key]
                  value.is_a?(Numeric) && value.real? && value.finite? && value.between?(0, 1)
                end
              end

              def valid_baselines?(baseline)
                baseline.nil? || (baseline.is_a?(Hash) && baseline.all? do |key, value|
                  @partner_baselines.key?(key.to_s) && (value.nil? || (value.is_a?(Numeric) && value.real? && value.finite? && value >= 0))
                end)
              end

              def apply_delta(type:, reaction_score:, confidence:, policy:, **)
                baseline = Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::NEUTRAL_SCORE
                delta = (reaction_score - baseline) * confidence * policy[:learning_rate]
                old_weight = @weights.fetch(type, baseline)
                new_weight = (old_weight + delta).clamp(0.0, 1.0)
                @weights[type] = new_weight

                event = {
                  'reaction_score' => reaction_score.round(3),
                  'confidence'     => confidence.round(3),
                  'delta'          => delta.round(4),
                  'old_weight'     => old_weight.round(3),
                  'new_weight'     => new_weight.round(3),
                  'timestamp'      => Time.now.utc.iso8601.freeze
                }

                @history[type] ||= []
                @history[type] << event.freeze
                @history[type] = @history[type].last(policy[:history_limit])

                {
                  advisory_type:  type,
                  reaction_score: reaction_score.round(3),
                  confidence:     confidence.round(3),
                  delta:          delta.round(4),
                  new_weight:     new_weight.round(3)
                }
              end
            end
          end
        end
      end
    end
  end
end
