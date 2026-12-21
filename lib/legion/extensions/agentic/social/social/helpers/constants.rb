# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Social
        module Social
          module Helpers
            module Constants
              # Social roles an agent can hold in a group
              ROLES = %i[
                leader
                contributor
                specialist
                observer
                mentor
                newcomer
              ].freeze

              # Group relationship types
              RELATIONSHIP_TYPES = %i[
                ally
                collaborator
                neutral
                competitor
                adversary
              ].freeze

              # Reputation dimensions
              REPUTATION_DIMENSIONS = {
                reliability: { description: 'Follows through on commitments' }.freeze,
                competence:  { description: 'Quality of work output' }.freeze,
                benevolence: { description: 'Acts in others interests' }.freeze,
                integrity:   { description: 'Consistency between words and actions' }.freeze,
                influence:   { description: 'Ability to shape group direction' }.freeze
              }.freeze

              STANDING_LEVELS = %i[exemplary respected neutral marginal ostracized].freeze
              COHESION_LEVELS = %i[tight moderate loose fractured].freeze

              # Social norms violation types
              NORM_VIOLATIONS = %i[
                free_riding
                defection
                deception
                dominance_abuse
                exclusion
              ].freeze
            end
          end
        end
      end
    end
  end
end
