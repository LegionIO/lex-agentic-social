# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/calibration/feedback'
require 'legion/extensions/agentic/social/calibration/helpers/calibration_registry'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Runners
            module Calibration
              include Legion::Logging::Helper
              extend self

              def update_calibration(observation: nil, identity: nil, agent_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} observation=#{observation.is_a?(Hash)} scoped=#{!agent_id.nil?}")
                unless observation.is_a?(Hash)
                  log.debug("[calibration] action=#{__method__} reason=no_observation")
                  return { success: true, skipped: :no_observation }
                end

                # Pre-delivery clients put a human in the observation. That
                # lookup cannot consume a delivered or agent-bound receipt.
                inferred = identity.nil? && agent_id.nil? && observation[:agent_id].nil? && !observation[:identity].nil?
                identity = observation[:identity] if inferred
                scope = { identity: identity, agent_id: agent_id }
                error = scope_error(scope, observation)
                if error
                  log.warn("[calibration] action=#{__method__} reason=#{error}")
                  return { success: true, skipped: error }
                end

                store = calibration_store(identity: identity, agent_id: agent_id)
                result = store.evaluate_reaction(observation: observation.merge(scope.compact), legacy_only: inferred)
                if agent_id.nil? && Legion::Extensions::Agentic::Social::Calibration::Feedback.direct_turn?(**observation)
                  store.update_baseline(latency: observation[:latency], length: observation[:content_length])
                end
                unless result
                  log.debug("[calibration] action=#{__method__} reason=no_advisory")
                  return { success: true, skipped: :no_advisory }
                end

                reply = result.merge(weights: store.calibration_weights)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} changes=#{reply[:deltas].size} skipped=#{reply[:skipped] || :none} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def record_advisory_meta(advisory_id:, advisory_types:, applied: nil, identity: nil, agent_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} applied=#{!applied.nil?} scoped=#{!agent_id.nil?}")
                unless applied.nil? || applied.is_a?(Hash)
                  log.warn("[calibration] action=#{__method__} reason=invalid_receipt")
                  return { success: false, error: :invalid_receipt }
                end

                if Legion::Extensions::Agentic::Social::Calibration::Helpers::Receipts.legacy?(agent_id: agent_id, applied: applied)
                  identity ||= applied&.dig(:identity)
                end
                scope = { identity: identity, agent_id: agent_id }
                error = scope_error(scope, applied || {})
                if error
                  log.warn("[calibration] action=#{__method__} reason=#{error}")
                  return { success: false, error: error }
                end

                store = calibration_store(identity: identity, agent_id: agent_id)
                recorded = store.record_advisory(advisory_id: advisory_id, advisory_types: advisory_types, applied: applied)
                reply = recorded ? { success: true } : { success: false, error: :unmatched_or_duplicate_advisory }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[calibration] action=#{__method__} reason=unmatched_or_duplicate_advisory") unless recorded
                log.info("[calibration] action=#{__method__} recorded=#{recorded} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def detect_explicit_feedback(content:, **metadata)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} text=#{content.is_a?(String)}")
                feedback = Legion::Extensions::Agentic::Social::Calibration.feedback(content: content, **metadata)
                reply = { success: true, feedback: feedback }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} decision=#{feedback} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def calibration_weights(identity: nil, agent_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} scoped=#{!agent_id.nil?}")
                store = calibration_store(identity: identity, agent_id: agent_id)
                reply = { success: true, weights: store.calibration_weights }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} weights=#{reply[:weights].size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def calibration_stats(identity: nil, agent_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} scoped=#{!agent_id.nil?}")
                store = calibration_store(identity: identity, agent_id: agent_id)
                reply = {
                  success:        true,
                  weights:        store.calibration_weights,
                  history_counts: store.history.transform_values(&:size),
                  dirty:          store.dirty?
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} weights=#{reply[:weights].size} dirty=#{reply[:dirty]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # Keep legacy entry points callable without scanning unrelated histories,
              # sending raw observations to an LLM or publishing private relationships.
              def sync_partner_knowledge(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} source=partner_data")
                reply = { success: true, status: :skipped, skipped: :private_partner_data,
                  results: { preferences: { skipped: :private_partner_data, preferences_extracted: 0 },
                             promotion:   { skipped: :private_partner_data, promoted: 0 } } }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} skipped=private_partner_data duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def extract_preferences_via_llm(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} source=partner_data")
                reply = { success: true, status: :skipped, skipped: :private_partner_data, preferences_extracted: 0 }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} skipped=private_partner_data duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def promote_partner_knowledge(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[calibration] action=#{__method__} source=partner_data")
                reply = { success: true, status: :skipped, skipped: :private_partner_data, promoted: 0 }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[calibration] action=#{__method__} skipped=private_partner_data duration_ms=#{elapsed_ms.round(3)}")
                reply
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
