# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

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

              NEUTRAL_SCORE = 0.5

              TAG_PREFIX = %w[bond calibration].freeze
              WEIGHTS_TAGS = (TAG_PREFIX + ['weights']).freeze
              HISTORY_TAG_PREFIX = (TAG_PREFIX + ['history']).freeze

              PROMOTABLE_TAGS = [].freeze

              module_function

              def advisory_type?(type:, **)
                ADVISORY_TYPES.any? { |name| name == type || name.to_s == type }
              end

              def suppressed?(score)
                suppress?(score: score)
              end

              def suppress?(score:, **)
                policy = Legion::Extensions::Agentic::Social.settings[:calibration]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
                score < policy[:suppression_threshold]
              end
            end
          end
        end
      end
    end
  end
end
