# frozen_string_literal: true

require 'legion/extensions/agentic/social/attachment/version'
require 'legion/extensions/agentic/social/attachment/helpers/constants'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_model'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_store'
require 'legion/extensions/agentic/social/attachment/runners/attachment'
require 'legion/extensions/agentic/social/attachment/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
