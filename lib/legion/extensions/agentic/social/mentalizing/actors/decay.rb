# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/settings'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mentalizing
          module Actor
            class Decay < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Mentalizing::Runners::Mentalizing
              end

              def runner_function
                'update_mentalizing'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:mentalizing]
                seconds = policy[:decay_interval_seconds] if policy.is_a?(Hash)
                raise ArgumentError, 'mentalizing.decay_interval_seconds must be a positive integer' unless seconds.is_a?(Integer) && seconds.positive?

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
