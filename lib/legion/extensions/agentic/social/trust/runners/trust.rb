# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/policy'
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
                entry = trust_map.entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                if entry
                  log.debug '[trust] lookup found=true'
                  { found: true, trust: entry }
                else
                  log.debug '[trust] lookup found=false'
                  { found: false, agent_id: agent_id, domain: domain }
                end
              end

              # Retain the existing mesh runner name while clients move to trust.
              alias get_trust trust

              def record_trust_interaction(agent_id:, positive:, domain: :general, partner_identity: nil, **)
                entry = trust_map.record_interaction(agent_id: agent_id, domain: domain, positive: positive, partner_identity: partner_identity)
                msg = "[trust] interaction positive=#{positive} " \
                      "composite=#{entry[:composite].round(2)} total=#{entry[:interaction_count]}"
                log.info msg
                {
                  agent_id:     agent_id,
                  domain:       domain,
                  positive:     positive,
                  composite:    entry[:composite],
                  interactions: entry[:interaction_count]
                }
              end

              def reinforce_trust_dimension(agent_id:, dimension:, domain: :general, amount: nil, partner_identity: nil, **)
                amt = amount || Legion::Extensions::Agentic::Social::Helpers::Policy.trust[:reinforcement]
                trust_map.reinforce_dimension(agent_id: agent_id, domain: domain, dimension: dimension, amount: amt, partner_identity: partner_identity)
                entry = trust_map.entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                log.debug "[trust] reinforce amount=#{amt} composite=#{entry[:composite].round(2)}"
                { agent_id: agent_id, domain: domain, dimension: dimension, composite: entry[:composite] }
              end

              def decay_trust(**)
                decayed = trust_map.decay_all
                log.debug "[trust] decay cycle: entries_updated=#{decayed}"
                { decayed: decayed }
              end

              def trusted_agents(domain: :general, min_trust: nil, partner_identity: nil, **)
                min = min_trust || Legion::Extensions::Agentic::Social::Helpers::Policy.trust[:consider_threshold]
                agents = trust_map.trusted_agents(domain: domain, min_trust: min, partner_identity: partner_identity)
                log.debug "[trust] trusted agents: domain=#{domain} min=#{min} count=#{agents.size}"
                { agents: agents, count: agents.size }
              end

              def delegatable_agents(domain: :general, partner_identity: nil, **)
                agents = trust_map.delegatable_agents(domain: domain, partner_identity: partner_identity)
                log.debug "[trust] delegatable agents: domain=#{domain} count=#{agents.size}"
                { agents: agents, count: agents.size }
              end

              def trust_status(**)
                { total_entries: trust_map.count }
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
