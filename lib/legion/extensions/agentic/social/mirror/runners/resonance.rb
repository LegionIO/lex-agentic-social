# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_engine'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Runners
            module Resonance
              extend self
              include Legion::Logging::Helper

              def empathic_resonance(agent_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || mirror_engine
                value = eng.empathic_resonance(agent_id)
                accuracy = eng.simulation_accuracy_for(agent_id)

                empathy_label = Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants.label_for(
                  Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::EMPATHY_LABELS, value
                )
                resonance_label = Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants.label_for(
                  Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::RESONANCE_LABELS, value
                )

                log.debug "[cognitive_mirror] resonance agent=#{agent_id} " \
                          "value=#{value.round(3)} empathy=#{empathy_label}"

                reply = {
                  success:          true,
                  agent_id:         agent_id,
                  resonance:        value,
                  resonance_label:  resonance_label,
                  empathy_label:    empathy_label,
                  accuracy:         accuracy,
                  event_count:      eng.events_for(agent_id).size,
                  simulation_count: eng.simulations_for(agent_id).size
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} events=#{reply[:event_count]} simulations=#{reply[:simulation_count]} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def decay_resonances(agent_id: nil, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || mirror_engine

                reply = if agent_id
                          eng.decay_resonance(agent_id)
                          after = eng.empathic_resonance(agent_id)
                          log.debug "[cognitive_mirror] resonance decayed agent=#{agent_id} after=#{after.round(3)}"
                          { success: true, agent_id: agent_id, resonance_after: after }
                        else
                          eng.decay_all_resonances
                          summary = eng.known_agents.to_h { |id| [id, eng.empathic_resonance(id)] }
                          log.debug "[cognitive_mirror] global resonance decay agents=#{summary.size}"
                          { success: true, agents_decayed: summary.size, resonances: summary }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} single_agent=#{!agent_id.nil?} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def resonance_summary(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mirror] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng = engine || mirror_engine
                agents = eng.known_agents

                summary = agents.map do |id|
                  value = eng.empathic_resonance(id)
                  {
                    agent_id:      id,
                    resonance:     value,
                    empathy_label: Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants.label_for(
                      Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants::EMPATHY_LABELS, value
                    )
                  }
                end

                reply = { success: true, agents: summary, total: agents.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror] action=#{__method__} agents=#{agents.size} duration_ms=#{elapsed_ms.round(3)}")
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
