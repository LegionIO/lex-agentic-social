# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          module Helpers
            module TrustModel
              # Trust is emergent, multidimensional, domain-specific (spec design-decisions-v5 #4)
              TRUST_DIMENSIONS = %i[reliability competence integrity benevolence].freeze

              # Legacy snapshots omitted unobserved dimensions. Preserve the
              # original interpretation regardless of new-entry policy.
              NEUTRAL_TRUST = 0.3

              module_function

              def new_trust_entry(agent_id:, domain: :general, **)
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                initial = policy[:initial_trust]
                {
                  agent_id:          agent_id,
                  domain:            domain,
                  dimensions:        TRUST_DIMENSIONS.to_h { |d| [d, initial] },
                  composite:         initial,
                  interaction_count: 0,
                  positive_count:    0,
                  negative_count:    0,
                  last_interaction:  nil,
                  created_at:        Time.now.utc
                }
              end

              def composite_score(dimensions:, **)
                return 0.0 if dimensions.empty?

                dimensions.values.sum / dimensions.size
              end

              def clamp(value:, min: 0.0, max: 1.0, **)
                value.clamp(min, max)
              end
            end
          end
        end
      end
    end
  end
end
