# frozen_string_literal: true

require 'legion/extensions/agentic/social/governance/version'
require 'legion/extensions/agentic/social/governance/helpers/layers'
require 'legion/extensions/agentic/social/governance/helpers/proposal'
require 'legion/extensions/agentic/social/governance/runners/governance'
require 'legion/extensions/agentic/social/governance/runners/shadow_ai'
require 'legion/extensions/agentic/social/governance/actors/shadow_ai_scan'
require 'legion/extensions/agentic/social/governance/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
