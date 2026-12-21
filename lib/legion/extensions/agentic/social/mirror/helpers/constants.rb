# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Helpers
            module Constants
              ACTION_TYPES = %i[
                movement
                communication
                decision
                emotional_expression
                creative_act
                analytical_task
                social_interaction
                unknown
              ].freeze

              RESONANCE_LABELS = %i[minimal low moderate high deep].freeze
              CONFIDENCE_LABELS = %i[uncertain tentative plausible confident certain].freeze
              EMPATHY_LABELS = %i[detached aware attuned resonant immersed].freeze

              def self.label_for(labels, value, **)
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                bounds = policy[:label_upper_bounds]
                index = RESONANCE_LABELS.index { |level| level == :deep || value <= bounds[level] }
                labels.fetch(index)
              end
            end
          end
        end
      end
    end
  end
end
