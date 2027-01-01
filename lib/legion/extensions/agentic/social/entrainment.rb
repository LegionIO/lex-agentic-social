# frozen_string_literal: true

require 'legion/extensions/agentic/social/entrainment/version'
require 'legion/extensions/agentic/social/entrainment/helpers/constants'
require 'legion/extensions/agentic/social/entrainment/helpers/pairing'
require 'legion/extensions/agentic/social/entrainment/helpers/entrainment_engine'
require 'legion/extensions/agentic/social/entrainment/runners/cognitive_entrainment'
require 'legion/extensions/agentic/social/entrainment/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Entrainment
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
