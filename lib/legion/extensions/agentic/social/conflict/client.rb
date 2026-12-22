# frozen_string_literal: true

require 'legion/extensions/agentic/social/conflict/helpers/severity'
require 'legion/extensions/agentic/social/conflict/helpers/conflict_log'
require 'legion/extensions/agentic/social/conflict/runners/conflict'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          class Client
            include Legion::Extensions::Agentic::Social::Conflict::Runners::Conflict

            def initialize(**)
              @conflict_log = Legion::Extensions::Agentic::Social::Conflict::Helpers::ConflictLog.new
            end

            private

            attr_reader :conflict_log
          end
        end
      end
    end
  end
end
