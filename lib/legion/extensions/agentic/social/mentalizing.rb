# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/social/mentalizing/version'
require 'legion/extensions/agentic/social/mentalizing/helpers/constants'
require 'legion/extensions/agentic/social/mentalizing/helpers/belief_attribution'
require 'legion/extensions/agentic/social/mentalizing/helpers/mental_model'
require 'legion/extensions/agentic/social/mentalizing/runners/mentalizing'
require 'legion/extensions/agentic/social/mentalizing/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mentalizing
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
