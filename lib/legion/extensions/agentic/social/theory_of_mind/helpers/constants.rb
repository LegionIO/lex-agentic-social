# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Social
        module TheoryOfMind
          module Helpers
            module Constants
              PERSPECTIVE_DIMENSIONS = %i[
                knowledge
                goals
                emotional_state
                constraints
                recent_actions
              ].freeze

              BELIEF_SOURCES = %i[
                direct_observation
                communication
                inference
                reputation
                behavioral_pattern
              ].freeze

              PREDICTION_OUTCOMES = %i[
                correct
                partially_correct
                incorrect
                unresolved
              ].freeze
            end
          end
        end
      end
    end
  end
end
