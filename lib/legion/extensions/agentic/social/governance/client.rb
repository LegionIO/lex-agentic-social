# frozen_string_literal: true

require 'legion/extensions/agentic/social/governance/helpers/layers'
require 'legion/extensions/agentic/social/governance/helpers/proposal'
require 'legion/extensions/agentic/social/governance/runners/governance'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          class Client
            include Legion::Extensions::Agentic::Social::Governance::Runners::Governance

            # Action validation needs no proposal or storage reads.
            def initialize(proposal_store: nil, **)
              @proposal_store = proposal_store
            end
          end
        end
      end
    end
  end
end
