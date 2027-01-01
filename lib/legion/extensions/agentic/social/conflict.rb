# frozen_string_literal: true

require 'legion/extensions/agentic/social/conflict/version'
require 'legion/extensions/agentic/social/conflict/helpers/severity'
require 'legion/extensions/agentic/social/conflict/helpers/conflict_log'
require 'legion/extensions/agentic/social/conflict/helpers/llm_enhancer'
require 'legion/extensions/agentic/social/conflict/runners/conflict'
require 'legion/extensions/agentic/social/conflict/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
