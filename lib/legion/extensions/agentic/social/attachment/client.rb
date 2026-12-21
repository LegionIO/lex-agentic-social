# frozen_string_literal: true

require 'legion/extensions/agentic/social/attachment/runners/attachment'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          class Client
            include Legion::Extensions::Agentic::Social::Attachment::Runners::Attachment
          end
        end
      end
    end
  end
end
