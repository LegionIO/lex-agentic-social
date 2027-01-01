# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Actor
            class VoteTimeout < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Governance::Runners::Governance
              end

              def runner_function
                'timeout_proposals'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                seconds = policy[:vote_sweep_interval_seconds]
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
