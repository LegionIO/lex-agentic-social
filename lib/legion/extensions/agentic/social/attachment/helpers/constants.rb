# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          module Helpers
            module Constants
              # Bond lifecycle stages
              BOND_STAGES = %i[initial forming established deep].freeze

              # Attachment style classifications
              ATTACHMENT_STYLES = %i[secure anxious avoidant].freeze

              # Apollo Local tag prefix
              TAG_PREFIX = %w[bond attachment].freeze
            end
          end
        end
      end
    end
  end
end
