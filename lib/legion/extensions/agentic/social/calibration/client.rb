# frozen_string_literal: true

require 'legion/extensions/agentic/social/calibration/runners/calibration'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          class Client
            include Legion::Extensions::Agentic::Social::Calibration::Runners::Calibration

            def initialize(calibration_store: nil, calibration_registry: nil, **)
              @calibration_store = calibration_store || Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore.new
              @calibration_registry = calibration_registry || Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationRegistry.new
            end

            # In-process only. The host has already recorded the actual delivery
            # and classified one direct human reply before committing its claim.
            def apply_claimed_feedback(identity:, agent_id:, receipt_id:, sequence:, advisory_types:, feedback:, applied:, **)
              started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
              log.debug("[calibration] action=#{__method__} applied=#{applied.is_a?(Hash)}")
              unless applied.is_a?(Hash) && identity && agent_id
                log.warn("[calibration] action=#{__method__} reason=invalid_claim")
                return { success: false, reason: :invalid_claim }
              end

              error = scope_error({ identity: identity, agent_id: agent_id }, applied)
              if error
                log.warn("[calibration] action=#{__method__} reason=#{error}")
                return { success: false, reason: error }
              end

              reply = calibration_store(identity: identity, agent_id: agent_id).apply_claimed_feedback(
                receipt_id: receipt_id, sequence: sequence, advisory_types: advisory_types, feedback: feedback, applied: applied
              )
              elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
              log.warn("[calibration] action=#{__method__} reason=#{reply[:reason]}") unless reply[:success]
              log.info("[calibration] action=#{__method__} accepted=#{reply[:success]} replayed=#{reply[:replayed] == true} " \
                       "duration_ms=#{elapsed_ms.round(3)}")
              reply
            end
          end
        end
      end
    end
  end
end
