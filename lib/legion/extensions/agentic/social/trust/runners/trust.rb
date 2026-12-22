# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/trust/helpers/trust_map'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          module Runners
            module Trust
              extend self
              include Legion::Logging::Helper

              def trust(agent_id:, domain: :general, partner_identity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                entry = trust_map.entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                reply = if entry
                          log.debug '[trust] lookup found=true'
                          { found: true, trust: entry }
                        else
                          log.debug '[trust] lookup found=false'
                          { found: false, agent_id: agent_id, domain: domain }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} found=#{reply[:found]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # Retain the existing mesh runner name while clients move to trust.
              alias get_trust trust

              def record_trust_interaction(agent_id:, positive:, domain: :general, partner_identity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[trust] action=#{__method__} scoped=#{!partner_identity.nil?}")
                entry = trust_map.record_interaction(agent_id: agent_id, domain: domain, positive: positive, partner_identity: partner_identity)
                msg = "[trust] interaction positive=#{positive} " \
                      "composite=#{entry[:composite].round(2)} total=#{entry[:interaction_count]}"
                log.info msg
                reply = {
                  agent_id:     agent_id,
                  domain:       domain,
                  positive:     positive,
                  composite:    entry[:composite],
                  interactions: entry[:interaction_count]
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} interactions=#{entry[:interaction_count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reinforce_trust_dimension(agent_id:, dimension:, domain: :general, amount: nil, partner_identity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                trust_map.reinforce_dimension(agent_id: agent_id, domain: domain, dimension: dimension, amount: amount, partner_identity: partner_identity)
                entry = trust_map.entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                log.debug "[trust] reinforce composite=#{entry[:composite].round(2)}"
                reply = { agent_id: agent_id, domain: domain, dimension: dimension, composite: entry[:composite] }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} composite=#{entry[:composite].round(2)} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def decay_trust(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                decayed = trust_map.decay_all
                log.debug "[trust] decay cycle: entries_updated=#{decayed}"
                reply = { decayed: decayed }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} entries=#{decayed} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def trusted_agents(domain: :general, min_trust: nil, partner_identity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                agents = trust_map.trusted_agents(domain: domain, min_trust: min_trust, partner_identity: partner_identity)
                log.debug "[trust] trusted agents: domain=#{domain} count=#{agents.size}"
                reply = { agents: agents, count: agents.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def delegatable_agents(domain: :general, partner_identity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                agents = trust_map.delegatable_agents(domain: domain, partner_identity: partner_identity)
                log.debug "[trust] delegatable agents: domain=#{domain} count=#{agents.size}"
                reply = { agents: agents, count: agents.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def trust_status(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[trust] action=#{__method__} phase=start")
                reply = { total_entries: trust_map.count }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[trust] action=#{__method__} entries=#{reply[:total_entries]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def trust_map
                @trust_map ||= Legion::Extensions::Agentic::Social::Trust::Helpers::TrustMap.new
              end
            end
          end
        end
      end
    end
  end
end
