# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/social/mirror_system/version'
require 'legion/extensions/agentic/social/mirror_system/helpers/constants'
require 'legion/extensions/agentic/social/mirror_system/helpers/observed_behavior'
require 'legion/extensions/agentic/social/mirror_system/helpers/mirror_system'
require 'legion/extensions/agentic/social/mirror_system/runners/mirror'
require 'legion/extensions/agentic/social/mirror_system/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module MirrorSystem
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
