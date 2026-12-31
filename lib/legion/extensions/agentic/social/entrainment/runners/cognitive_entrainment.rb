# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Entrainment
          module Runners
            module CognitiveEntrainment
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def create_entrainment_pairing(agent_a:, agent_b:, domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                known = engine.pairings_for(agent_id: agent_a).select { |pairing| pairing.domain == domain }
                pairing = engine.create_pairing(agent_a: agent_a, agent_b: agent_b, domain: domain)
                created = known.none? { |candidate| candidate.involves?(agent_b) }
                log.debug '[cognitive_entrainment] pairing ' \
                          "#{agent_a}<->#{agent_b} domain=#{domain} id=#{pairing.id[0..7]}"
                reply = { success: true, pairing_id: pairing.id, agent_a: agent_a,
                  agent_b: agent_b, domain: domain, synchrony: pairing.synchrony, created: created }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} created=#{created} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def record_entrainment_interaction(pairing_id:, aligned:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = engine.record_interaction(pairing_id: pairing_id, aligned: aligned)
                log.debug '[cognitive_entrainment] interaction ' \
                          "id=#{pairing_id[0..7]} aligned=#{aligned}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[entrainment] action=#{__method__} reason=#{result[:reason]}") unless result[:success]
                log.info("[entrainment] action=#{__method__} success=#{result[:success]} duration_ms=#{elapsed_ms.round(3)}")
                result
              end

              def pairings_for_agent(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                pairings = engine.pairings_for(agent_id: agent_id)
                log.debug '[cognitive_entrainment] pairings_for ' \
                          "agent=#{agent_id} count=#{pairings.size}"
                reply = { success: true, agent_id: agent_id,
                  pairings: pairings.map(&:to_h), count: pairings.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def entrained_partners(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                partners = engine.entrained_partners(agent_id: agent_id)
                log.debug '[cognitive_entrainment] entrained_partners ' \
                          "agent=#{agent_id} count=#{partners.size}"
                reply = { success: true, agent_id: agent_id, partners: partners, count: partners.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def strongest_entrainment_pairings(limit: 5, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                pairings = engine.strongest_pairings(limit: limit)
                log.debug "[cognitive_entrainment] strongest count=#{pairings.size}"
                reply = { success: true, pairings: pairings.map(&:to_h), count: pairings.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def domain_entrainment(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                pairings = engine.by_domain(domain: domain)
                log.debug "[cognitive_entrainment] domain=#{domain} " \
                          "count=#{pairings.size}"
                reply = { success: true, domain: domain,
                  pairings: pairings.map(&:to_h), count: pairings.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def overall_entrainment_level(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                sync = engine.overall_entrainment
                log.debug "[cognitive_entrainment] overall_sync=#{sync.round(3)}"
                reply = { success: true, overall_synchrony: sync,
                  entrained_count: engine.entrained_pairings.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} entrained=#{reply[:entrained_count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_cognitive_entrainment(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                engine.drift_all
                pruned = engine.prune_independent
                log.debug "[cognitive_entrainment] drift+prune pruned=#{pruned}"
                reply = { success: true, pruned: pruned }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} pruned=#{pruned} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def cognitive_entrainment_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                stats = engine.to_h
                log.debug '[cognitive_entrainment] stats ' \
                          "total=#{stats[:total_pairings]}"
                reply = { success: true }.merge(stats)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[entrainment] action=#{__method__} pairings=#{stats[:total_pairings]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def engine
                @engine ||= Legion::Extensions::Agentic::Social::Entrainment::Helpers::EntrainmentEngine.new
              end
            end
          end
        end
      end
    end
  end
end
