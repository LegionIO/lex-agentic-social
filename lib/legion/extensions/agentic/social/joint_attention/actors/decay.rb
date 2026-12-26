# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/settings'

module Legion
  module Extensions
    module Agentic
      module Social
        module JointAttention
          module Actor
            class Decay < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::JointAttention::Runners::JointAttention
              end

              def runner_function
                'update_joint_attention'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:joint_attention]
                seconds = policy[:decay_interval_seconds] if policy.is_a?(Hash)
                raise ArgumentError, 'joint_attention.decay_interval_seconds must be a positive integer' unless seconds.is_a?(Integer) && seconds.positive?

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
