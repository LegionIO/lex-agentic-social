# frozen_string_literal: true

require 'legion/extensions/agentic/social/theory_of_mind/version'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/constants'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/agent_model'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/mental_state_tracker'
require 'legion/extensions/agentic/social/theory_of_mind/runners/theory_of_mind'
require 'legion/extensions/agentic/social/theory_of_mind/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module TheoryOfMind
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
