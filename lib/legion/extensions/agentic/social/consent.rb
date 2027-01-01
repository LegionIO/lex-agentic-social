# frozen_string_literal: true

require 'legion/extensions/agentic/social/consent/version'
require 'legion/extensions/agentic/social/consent/helpers/tiers'
require 'legion/extensions/agentic/social/consent/helpers/consent_map'
require 'legion/extensions/agentic/social/consent/runners/consent'
require 'legion/extensions/agentic/social/consent/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Consent
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
