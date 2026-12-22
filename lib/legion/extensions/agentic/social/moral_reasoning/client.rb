# frozen_string_literal: true

require 'legion/extensions/agentic/social/moral_reasoning/runners/moral_reasoning'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          class Client
            include Legion::Extensions::Agentic::Social::MoralReasoning::Runners::MoralReasoning

            def initialize(**); end
          end
        end
      end
    end
  end
end
