# frozen_string_literal: true

require 'legion/extensions/agentic/social/version'
require 'legion/extensions/agentic/social/settings'
require 'legion/extensions/agentic/social/mirror'
require 'legion/extensions/agentic/social/entrainment'
require 'legion/extensions/agentic/social/symbiosis'
require 'legion/extensions/agentic/social/apprenticeship'
require 'legion/extensions/agentic/social/theory_of_mind'
require 'legion/extensions/agentic/social/mentalizing'
require 'legion/extensions/agentic/social/social'
require 'legion/extensions/agentic/social/social_learning'
require 'legion/extensions/agentic/social/perspective_shifting'
require 'legion/extensions/agentic/social/trust'
require 'legion/extensions/agentic/social/conflict'
require 'legion/extensions/agentic/social/conscience'
require 'legion/extensions/agentic/social/consent'
require 'legion/extensions/agentic/social/moral_reasoning'
require 'legion/extensions/agentic/social/governance'
require 'legion/extensions/agentic/social/joint_attention'
require 'legion/extensions/agentic/social/mirror_system'
require 'legion/extensions/agentic/social/attachment'
require 'legion/extensions/agentic/social/calibration'
require 'legion/extensions/agentic/social/initiative'

module Legion
  module Extensions
    module Agentic
      module Social
        extend Legion::Extensions::Core if Legion::Extensions.const_defined? :Core, false

        def self.transport_required? = false
        def self.skills_required? = false
        def self.remote_invocable? = false
        def self.mcp_tools? = false
        def self.mcp_tools_deferred? = false
        def self.sticky_tools? = false
      end
    end
  end
end
