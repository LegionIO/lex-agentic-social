# frozen_string_literal: true

require 'legion/extensions/agentic/social/social/version'
require 'legion/extensions/agentic/social/social/helpers/constants'
require 'legion/extensions/agentic/social/social/helpers/social_graph'
require 'legion/extensions/agentic/social/social/runners/social'
require 'legion/extensions/agentic/social/social/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Social
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
