# frozen_string_literal: true

require 'legion/extensions/agentic/social/mirror/helpers/constants'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_event'
require 'legion/extensions/agentic/social/mirror/helpers/simulation'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_engine'
require 'legion/extensions/agentic/social/mirror/runners/observe'
require 'legion/extensions/agentic/social/mirror/runners/simulate'
require 'legion/extensions/agentic/social/mirror/runners/resonance'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          class Client
            include Legion::Extensions::Agentic::Social::Mirror::Runners::Observe
            include Legion::Extensions::Agentic::Social::Mirror::Runners::Simulate
            include Legion::Extensions::Agentic::Social::Mirror::Runners::Resonance

            def initialize(**)
              @mirror_engine = Legion::Extensions::Agentic::Social::Mirror::Helpers::MirrorEngine.new
            end

            private

            attr_reader :mirror_engine
          end
        end
      end
    end
  end
end
