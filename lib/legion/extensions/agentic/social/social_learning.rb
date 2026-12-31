# frozen_string_literal: true

require 'legion/extensions/agentic/social/social_learning/version'
require 'legion/extensions/agentic/social/social_learning/helpers/constants'
require 'legion/extensions/agentic/social/social_learning/helpers/observed_behavior'
require 'legion/extensions/agentic/social/social_learning/helpers/model_agent'
require 'legion/extensions/agentic/social/social_learning/helpers/social_learning_engine'
require 'legion/extensions/agentic/social/social_learning/runners/social_learning'
require 'legion/extensions/agentic/social/social_learning/client'

module Legion
  module Extensions
    module Agentic
      module Social
        module SocialLearning
          def self.remote_invocable? = false
          def self.mcp_tools? = false
        end
      end
    end
  end
end
