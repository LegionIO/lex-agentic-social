# frozen_string_literal: true

require 'legion/extensions/actors/every'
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
              def time = 86_400
            end
          end
        end
      end
    end
  end
end
