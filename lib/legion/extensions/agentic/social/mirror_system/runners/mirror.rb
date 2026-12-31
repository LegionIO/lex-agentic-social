# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module MirrorSystem
          module Runners
            module Mirror
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def observe_behavior(agent_id:, action:, domain:, context: nil, outcome: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                obs = mirror_system.observe(agent_id: agent_id, action: action, domain: domain, context: context, outcome: outcome)
                log.debug "[mirror] observe: agent=#{agent_id} action=#{action} domain=#{domain} " \
                          "resonance=#{obs.resonance.round(3)} count=#{obs.observation_count}"
                reply = { success: true, observation: obs.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} observations=#{obs.observation_count} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def imitate_behavior(action:, domain:, source_agent: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = mirror_system.imitate(action: action, domain: domain, source_agent: source_agent)
                reply = if result
                          log.debug "[mirror] imitate: action=#{action} domain=#{domain} " \
                                    "fidelity=#{result[:fidelity].round(3)}"
                          {
                            success:   true,
                            imitated:  true,
                            action:    action,
                            domain:    domain,
                            fidelity:  result[:fidelity].round(4),
                            source:    result[:observation].agent_id,
                            resonance: result[:observation].resonance.round(4)
                          }
                        else
                          log.debug "[mirror] imitate: action=#{action} domain=#{domain} no_observation"
                          { success: true, imitated: false, action: action, domain: domain }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} imitated=#{reply[:imitated]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def report_imitation_outcome(action:, domain:, success_flag:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                mirror_system.update_fidelity(action: action, domain: domain, success: success_flag)
                fidelity = mirror_system.fidelity_for(action, domain)
                log.debug "[mirror] outcome: action=#{action} domain=#{domain} " \
                          "success=#{success_flag} fidelity=#{fidelity.round(3)}"
                reply = { success: true, action: action, domain: domain, fidelity: fidelity.round(4) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} fidelity=#{reply[:fidelity]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def strongest_mirrors(count: 5, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                mirrors = mirror_system.strongest_mirrors(count)
                log.debug "[mirror] strongest: count=#{mirrors.size}"
                reply = { success: true, mirrors: mirrors.map(&:to_h), count: mirrors.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} count=#{mirrors.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def observations_for(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                observations = mirror_system.observations_for_agent(agent_id)
                log.debug "[mirror] observations_for: agent=#{agent_id} count=#{observations.size}"
                reply = { success: true, agent_id: agent_id, observations: observations.map(&:to_h), count: observations.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def observations_in(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                observations = mirror_system.observations_in_domain(domain)
                log.debug "[mirror] observations_in: domain=#{domain} count=#{observations.size}"
                reply = { success: true, domain: domain, observations: observations.map(&:to_h), count: observations.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def repertoire_status(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                rep = mirror_system.repertoire
                log.debug "[mirror] repertoire: size=#{rep.size}"
                reply = { success: true, repertoire: rep.values, size: rep.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} entries=#{rep.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_mirror(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                mirror_system.decay_all
                log.debug "[mirror] tick: observations=#{mirror_system.observation_count} " \
                          "repertoire=#{mirror_system.repertoire_size} agents=#{mirror_system.mirrored_agents.size}"
                reply = {
                  success:      true,
                  observations: mirror_system.observation_count,
                  repertoire:   mirror_system.repertoire_size,
                  agents:       mirror_system.mirrored_agents.size
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} observations=#{reply[:observations]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def mirror_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mirror_system] action=#{__method__} phase=start")
                reply = { success: true, stats: mirror_system.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mirror_system] action=#{__method__} observations=#{reply[:stats][:observations]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def mirror_system
                @mirror_system ||= Legion::Extensions::Agentic::Social::MirrorSystem::Helpers::MirrorSystem.new
              end
            end
          end
        end
      end
    end
  end
end
