# frozen_string_literal: true

require 'legion/extensions/agentic/social/moral_reasoning/version'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/constants'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/moral_foundation'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/dilemma'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/moral_engine'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/llm_enhancer'
require 'legion/extensions/agentic/social/moral_reasoning/runners/moral_reasoning'
require 'legion/extensions/agentic/social/moral_reasoning/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
