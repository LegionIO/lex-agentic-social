# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Helpers
            module Layers
              # Four governance layers (spec: governance-protocol-spec.md)
              GOVERNANCE_LAYERS = %i[agent_validation anomaly_detection human_deliberation transparency].freeze

              PROPOSAL_CATEGORIES = %i[policy_change resource_allocation access_control emergency protocol_update].freeze

              module_function

              def valid_layer?(layer)
                GOVERNANCE_LAYERS.include?(layer)
              end

              def valid_category?(category)
                PROPOSAL_CATEGORIES.include?(category)
              end

              def quorum_met?(votes, council_size, required_votes: nil, **)
                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                return false if council_size < policy[:min_council_size]

                required = (council_size * policy[:quorum_fraction]).ceil
                votes >= [required, required_votes].compact.max
              end

              def vote_expired?(proposal:, now: Time.now.utc, **)
                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                window = [policy[:vote_timeout_seconds], proposal[:vote_timeout_seconds]].compact.min
                now - proposal[:created_at] >= window
              end
            end
          end
        end
      end
    end
  end
end
