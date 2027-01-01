# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          module Actor
            class Decay < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Trust::Runners::Trust
              end

              def runner_function
                'decay_trust'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                seconds = policy[:decay_interval_seconds]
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
