# frozen_string_literal: true

require 'legion/extensions/agentic/social/conscience/version'
require 'legion/extensions/agentic/social/conscience/helpers/constants'
require 'legion/extensions/agentic/social/conscience/helpers/moral_evaluator'
require 'legion/extensions/agentic/social/conscience/helpers/moral_store'
require 'legion/extensions/agentic/social/conscience/runners/conscience'
require 'legion/extensions/agentic/social/conscience/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conscience
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
