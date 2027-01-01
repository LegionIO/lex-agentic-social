# frozen_string_literal: true

require 'legion/extensions/agentic/social/mirror/version'
require 'legion/extensions/agentic/social/mirror/helpers/constants'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_event'
require 'legion/extensions/agentic/social/mirror/helpers/simulation'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_engine'
require 'legion/extensions/agentic/social/mirror/runners/observe'
require 'legion/extensions/agentic/social/mirror/runners/simulate'
require 'legion/extensions/agentic/social/mirror/runners/resonance'
require 'legion/extensions/agentic/social/mirror/actors/resonance_decay'
require 'legion/extensions/agentic/social/mirror/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
