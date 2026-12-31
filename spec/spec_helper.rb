# frozen_string_literal: true

require 'bundler/setup'
require 'legion/logging'
require 'legion/settings'
require 'legion/cache/helper'
require 'legion/crypt/helper'
require 'legion/data/helper'
require 'legion/json/helper'
require 'legion/transport/helper'

module Legion
  module Extensions
    module Helpers
      module Lex
        include Legion::Logging::Helper
        include Legion::Settings::Helper
        include Legion::Cache::Helper
        include Legion::Crypt::Helper
        include Legion::Data::Helper
        include Legion::JSON::Helper
        include Legion::Transport::Helper
      end
    end

    module Actors
      class Every
        include Legion::Extensions::Helpers::Lex

        # Model the host DSL accessor: a no-argument read returns the stored
        # switch and a positional write stores it, so a spec can prove an
        # override never forwards context into the setter.
        def self.enabled(val = :_unset)
          if val == :_unset
            instance_variable_defined?(:@enabled) ? instance_variable_get(:@enabled) : true
          else
            instance_variable_set(:@enabled, val)
            val
          end
        end

        def enabled? = self.class.enabled
        def skip_or_run = yield
      end

      class Once
        include Legion::Extensions::Helpers::Lex
      end
    end
  end
end

$LOADED_FEATURES << 'legion/extensions/actors/every'
$LOADED_FEATURES << 'legion/extensions/actors/once'

require 'legion/extensions/agentic/social'

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!
  config.expect_with(:rspec) { |c| c.syntax = :expect }
end
