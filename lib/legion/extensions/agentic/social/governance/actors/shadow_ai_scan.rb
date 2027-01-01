# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/governance/runners/shadow_ai'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Actor
            class ShadowAiScan < Legion::Extensions::Actors::Every
              def runner_class = Legion::Extensions::Agentic::Social::Governance::Runners::ShadowAi
              def function = :full_scan

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                seconds = policy[:scan_interval_seconds]
                log.debug("Timer function=#{function} interval_seconds=#{seconds}")
                seconds
              end
            end
          end
        end
      end
    end
  end
end
