# frozen_string_literal: true

require 'legion/extensions/agentic/social/perspective_shifting/version'
require 'legion/extensions/agentic/social/perspective_shifting/helpers/constants'
require 'legion/extensions/agentic/social/perspective_shifting/helpers/perspective'
require 'legion/extensions/agentic/social/perspective_shifting/helpers/perspective_view'
require 'legion/extensions/agentic/social/perspective_shifting/helpers/shifting_engine'
require 'legion/extensions/agentic/social/perspective_shifting/runners/perspective_shifting'
require 'legion/extensions/agentic/social/perspective_shifting/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module PerspectiveShifting
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
