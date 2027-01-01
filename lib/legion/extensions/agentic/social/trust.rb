# frozen_string_literal: true

require 'legion/extensions/agentic/social/trust/version'
require 'legion/extensions/agentic/social/trust/helpers/trust_model'
require 'legion/extensions/agentic/social/trust/helpers/trust_map'
require 'legion/extensions/agentic/social/trust/runners/trust'
require 'legion/extensions/agentic/social/trust/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
