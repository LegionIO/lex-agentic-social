# frozen_string_literal: true

require 'legion/extensions/actors/every'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Actor
            class ResonanceDecay < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Mirror::Runners::Resonance
              end

              def runner_function
                'decay_resonances'
              end

              def time
                120
              end

              def run_now?
                false
              end

              # Decay only adjusts the hosted in-memory engine. It has no
              # downstream task or subtask to publish.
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
