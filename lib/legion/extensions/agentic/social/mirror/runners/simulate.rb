# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Runners
            module Simulate
              extend self
              include Legion::Logging::Helper

              def simulate_action(event_id:, confidence: Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::SIMULATION_CONFIDENCE_DEFAULT,
                                  engine: nil, **)
                eng = engine || mirror_engine

                event = eng.events.find { |e| e.id == event_id }
                unless event
                  log.debug "[cognitive_mirror] simulate_action: event_id=#{event_id} not found"
                  return { success: false, error: 'event not found', event_id: event_id }
                end

                sim = eng.simulate(event, confidence: confidence)
                eng.boost_resonance(event.agent_id)

                confidence_label = Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants.label_for(
                  Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::CONFIDENCE_LABELS, sim.confidence
                )
                log.debug "[cognitive_mirror] simulated event=#{event_id} " \
                          "confidence_tier=#{confidence_label} resonance=#{sim.emotional_resonance.round(3)}"

                { success: true, simulation: sim.to_h, confidence_tier: confidence_label }
              end

              def record_simulation_accuracy(simulation_id:, accuracy:, engine: nil, **)
                eng = engine || mirror_engine
                recorded = eng.record_accuracy(simulation_id, accuracy)

                unless recorded
                  log.debug "[cognitive_mirror] record_accuracy: simulation_id=#{simulation_id} not found"
                  return { success: false, error: 'simulation not found', simulation_id: simulation_id }
                end

                log.debug "[cognitive_mirror] accuracy recorded simulation=#{simulation_id} score=#{accuracy}"
                { success: true, simulation_id: simulation_id, accuracy: accuracy.to_f.clamp(0.0, 1.0) }
              end

              def simulation_history(limit: 20, engine: nil, **)
                eng = engine || mirror_engine
                history = eng.simulation_history(limit: limit)
                { success: true, simulations: history, count: history.size }
              end

              private

              def mirror_engine(**)
                return Legion::Extensions::Agentic::Social::Mirror::Helpers::MirrorEngine.hosted if is_a?(Module)

                @mirror_engine ||= Legion::Extensions::Agentic::Social::Mirror::Helpers::MirrorEngine.new
              end
            end
          end
        end
      end
    end
  end
end
