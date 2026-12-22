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
              return { success: false, reason: :invalid_claim } unless applied.is_a?(Hash) && identity && agent_id

              error = scope_error({ identity: identity, agent_id: agent_id }, applied)
              return { success: false, reason: error } if error

              calibration_store(identity: identity, agent_id: agent_id).apply_claimed_feedback(
                receipt_id: receipt_id, sequence: sequence, advisory_types: advisory_types, feedback: feedback, applied: applied
              )
            end
          end
        end
      end
    end
  end
end
