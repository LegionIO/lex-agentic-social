# frozen_string_literal: true

require 'securerandom'

require 'legion/extensions/agentic/social/symbiosis/version'
require 'legion/extensions/agentic/social/symbiosis/helpers/constants'
require 'legion/extensions/agentic/social/symbiosis/helpers/symbiotic_bond'
require 'legion/extensions/agentic/social/symbiosis/helpers/ecosystem'
require 'legion/extensions/agentic/social/symbiosis/helpers/symbiosis_engine'
require 'legion/extensions/agentic/social/symbiosis/runners/cognitive_symbiosis'
require 'legion/extensions/agentic/social/symbiosis/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Symbiosis
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
