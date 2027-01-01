# frozen_string_literal: true

require 'legion/extensions/agentic/social/calibration/feedback'
require 'legion/extensions/agentic/social/calibration/helpers/constants'
require 'legion/extensions/agentic/social/calibration/helpers/calibration_store'
require 'legion/extensions/agentic/social/calibration/helpers/calibration_registry'
require 'legion/extensions/agentic/social/calibration/runners/calibration'
require 'legion/extensions/agentic/social/calibration/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
