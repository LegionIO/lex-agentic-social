# frozen_string_literal: true

require 'legion/extensions/agentic/social/apprenticeship/version'
require 'legion/extensions/agentic/social/apprenticeship/helpers/apprenticeship_model'
require 'legion/extensions/agentic/social/apprenticeship/helpers/apprenticeship'
require 'legion/extensions/agentic/social/apprenticeship/helpers/apprenticeship_engine'
require 'legion/extensions/agentic/social/apprenticeship/runners/cognitive_apprenticeship'
require 'legion/extensions/agentic/social/apprenticeship/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Apprenticeship
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
