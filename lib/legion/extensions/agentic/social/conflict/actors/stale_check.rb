# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          module Actor
            class StaleCheck < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Conflict::Runners::Conflict
              end

              def runner_function
                'check_stale_conflicts'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:conflict]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.conflict!(policy: policy)
                seconds = policy[:stale_check_interval_seconds]
                log.debug("Timer function=#{runner_function} interval_seconds=#{seconds}")
                seconds
              end

              def run_now?
                false
              end

              def use_runner?
                false
              end

              def check_subtask?
                false
              end

              def generate_task?
                false
              end
            end
          end
        end
      end
    end
  end
end
