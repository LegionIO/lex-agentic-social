# frozen_string_literal: true

require 'legion/extensions/agentic/social/calibration/feedback'
require 'legion/extensions/agentic/social/calibration/helpers/calibration_registry'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Runners
            module Calibration
              extend self

              def update_calibration(observation: nil, identity: nil, agent_id: nil, **)
                return { success: true, skipped: :no_observation } unless observation.is_a?(Hash)

                # Pre-delivery clients put a human in the observation. That
                # lookup cannot consume a delivered or agent-bound receipt.
                inferred = identity.nil? && agent_id.nil? && observation[:agent_id].nil? && !observation[:identity].nil?
                identity = observation[:identity] if inferred
                scope = { identity: identity, agent_id: agent_id }
                error = scope_error(scope, observation)
                return { success: true, skipped: error } if error

                store = calibration_store(identity: identity, agent_id: agent_id)
                result = store.evaluate_reaction(observation: observation.merge(scope.compact), legacy_only: inferred)
                if agent_id.nil? && Legion::Extensions::Agentic::Social::Calibration::Feedback.direct_turn?(**observation)
                  store.update_baseline(latency: observation[:latency], length: observation[:content_length])
                end
                return { success: true, skipped: :no_advisory } unless result

                result.merge(weights: store.calibration_weights)
              end

              def record_advisory_meta(advisory_id:, advisory_types:, applied: nil, identity: nil, agent_id: nil, **)
                return { success: false, error: :invalid_receipt } unless applied.nil? || applied.is_a?(Hash)

                if Legion::Extensions::Agentic::Social::Calibration::Helpers::Receipts.legacy?(agent_id: agent_id, applied: applied)
                  identity ||= applied&.dig(:identity)
                end
                scope = { identity: identity, agent_id: agent_id }
                error = scope_error(scope, applied || {})
                return { success: false, error: error } if error

                store = calibration_store(identity: identity, agent_id: agent_id)
                recorded = store.record_advisory(advisory_id: advisory_id, advisory_types: advisory_types, applied: applied)
                recorded ? { success: true } : { success: false, error: :unmatched_or_duplicate_advisory }
              end

              def detect_explicit_feedback(content:, **metadata)
                feedback = Legion::Extensions::Agentic::Social::Calibration.feedback(content: content, **metadata)
                { success: true, feedback: feedback }
              end

              def calibration_weights(identity: nil, agent_id: nil, **)
                store = calibration_store(identity: identity, agent_id: agent_id)
                { success: true, weights: store.calibration_weights }
              end

              def calibration_stats(identity: nil, agent_id: nil, **)
                store = calibration_store(identity: identity, agent_id: agent_id)
                {
                  success:        true,
                  weights:        store.calibration_weights,
                  history_counts: store.history.transform_values(&:size),
                  dirty:          store.dirty?
                }
              end

              # Keep legacy entry points callable without scanning unrelated histories,
              # sending raw observations to an LLM or publishing private relationships.
              def sync_partner_knowledge(**)
                { success: true, status: :skipped, skipped: :private_partner_data,
                  results: { preferences: { skipped: :private_partner_data, preferences_extracted: 0 },
                             promotion:   { skipped: :private_partner_data, promoted: 0 } } }
              end

              def extract_preferences_via_llm(**)
                { success: true, status: :skipped, skipped: :private_partner_data, preferences_extracted: 0 }
              end

              def promote_partner_knowledge(**)
                { success: true, status: :skipped, skipped: :private_partner_data, promoted: 0 }
              end

              private

              def calibration_store(identity: nil, agent_id: nil)
                return @calibration_store ||= Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore.new if identity.nil? && agent_id.nil?

                @calibration_registry ||= Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationRegistry.new
                @calibration_registry.for(identity: identity, agent_id: agent_id)
              end

              def scope_error(scope, payload)
                return :unattributed_identity if scope[:agent_id] && scope[:identity].nil?
                return :unattributed_identity if scope.compact.values.any? { |value| value.to_s.strip.empty? }
                return :identity_mismatch if scope.any? { |key, value| payload[key] && payload[key].to_s != value.to_s }

                nil
              end
            end
          end
        end
      end
    end
  end
end
