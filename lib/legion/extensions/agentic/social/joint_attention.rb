# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/social/joint_attention/version'
require 'legion/extensions/agentic/social/joint_attention/helpers/constants'
require 'legion/extensions/agentic/social/joint_attention/helpers/attention_target'
require 'legion/extensions/agentic/social/joint_attention/helpers/joint_focus_manager'
require 'legion/extensions/agentic/social/joint_attention/runners/joint_attention'
require 'legion/extensions/agentic/social/joint_attention/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module JointAttention
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
