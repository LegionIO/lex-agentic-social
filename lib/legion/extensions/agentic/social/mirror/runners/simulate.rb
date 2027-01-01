# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_engine'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Runners
            module Simulate
              extend self
              include Legion::Logging::Helper

              def simulate_action(event_id:, confidence: nil, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mirror] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng = engine || mirror_engine

                event = eng.events.find { |e| e.id == event_id }
                unless event
                  log.debug "[cognitive_mirror] simulate_action: event_id=#{event_id} not found"
                  log.warn("[mirror] action=#{__method__} reason=event_not_found")
                  return { success: false, error: 'event not found', event_id: event_id }
                end

                sim = eng.simulate(event, confidence: confidence)
                eng.boost_resonance(event.agent_id)

                confidence_label = Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants.label_for(
                  Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::CONFIDENCE_LABELS, sim.confidence
                )
                log.debug "[cognitive_mirror] simulated event=#{event_id} " \
                          "confidence_tier=#{confidence_label} resonance=#{sim.emotional_resonance.round(3)}"

                reply = { success: true, simulation: sim.to_h, confidence_tier: confidence_label }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} confidence_tier=#{confidence_label} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def record_simulation_accuracy(simulation_id:, accuracy:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mirror] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng = engine || mirror_engine
                recorded = eng.record_accuracy(simulation_id, accuracy)

                unless recorded
                  log.debug "[cognitive_mirror] record_accuracy: simulation_id=#{simulation_id} not found"
                  log.warn("[mirror] action=#{__method__} reason=simulation_not_found")
                  return { success: false, error: 'simulation not found', simulation_id: simulation_id }
                end

                log.debug "[cognitive_mirror] accuracy recorded simulation=#{simulation_id} score=#{accuracy}"
                reply = { success: true, simulation_id: simulation_id, accuracy: accuracy.to_f.clamp(0.0, 1.0) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} accuracy=#{reply[:accuracy]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def simulation_history(limit: nil, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mirror] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng = engine || mirror_engine
                history = eng.simulation_history(limit: limit)
                reply = { success: true, simulations: history, count: history.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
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
