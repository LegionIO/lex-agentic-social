# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Helpers
            module Constants
              ADVISORY_TYPES = %i[
                tone_adjustment
                verbosity_adjustment
                format_adjustment
                context_injection
                partner_hint
              ].freeze

              EMA_ALPHA = 0.1
              NEUTRAL_SCORE = 0.5
              SUPPRESSION_THRESHOLD = 0.4
              HIGH_CALIBRATION = 0.7
              MAX_HISTORY = 50

              TAG_PREFIX = %w[bond calibration].freeze
              WEIGHTS_TAGS = (TAG_PREFIX + ['weights']).freeze
              HISTORY_TAG_PREFIX = (TAG_PREFIX + ['history']).freeze

              FEEDBACK_STRENGTH = 0.35
              SIGNAL_WEIGHTS = {
                explicit_feedback: FEEDBACK_STRENGTH,
                response_latency:  0.20,
                message_length:    0.15,
                direct_address:    0.15,
                continuation:      0.15
              }.freeze
              MAX_ADVISORIES = 256
              ADVISORY_TTL = 3600
              PROMOTABLE_TAGS = [].freeze

              module_function

              def advisory_type?(type:, **)
                ADVISORY_TYPES.any? { |name| name == type || name.to_s == type }
              end

              def suppressed?(score)
                score < SUPPRESSION_THRESHOLD
              end
            end
          end
        end
      end
    end
  end
end
