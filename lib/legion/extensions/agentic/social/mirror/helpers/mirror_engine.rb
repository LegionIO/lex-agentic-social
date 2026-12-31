# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/mirror/helpers/constants'
require 'legion/extensions/agentic/social/mirror/helpers/mirror_event'
require 'legion/extensions/agentic/social/mirror/helpers/simulation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mirror
          module Helpers
            class MirrorEngine
              include Legion::Logging::Helper

              INTENT_MAP = {
                communication:        :inform_or_persuade,
                decision:             :resolve_uncertainty,
                emotional_expression: :signal_internal_state,
                creative_act:         :generate_novelty,
                analytical_task:      :reduce_uncertainty,
                social_interaction:   :build_relationship,
                movement:             :change_position
              }.freeze

              attr_reader :events, :simulations, :resonance_map

              # The host invokes Observe, Simulate and Resonance on three separate modules.
              # Standalone clients continue to construct their own engine.
              @hosted_lock = Mutex.new

              def self.hosted(**)
                @hosted_lock.synchronize { @hosted ||= new }
              end

              def initialize(**)
                @events        = []
                @simulations   = []
                @resonance_map = Hash.new do
                  policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                  Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                  policy[:default_resonance]
                end
              end

              def observe(agent_id:, action_type:, context: {}, emotional_valence: 0.0, **)
                log.debug("[mirror] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                event = Legion::Extensions::Agentic::Social::Mirror::Helpers::MirrorEvent.new(
                  agent_id:          agent_id,
                  action_type:       action_type,
                  context:           context,
                  emotional_valence: emotional_valence
                )
                @events << event
                @events.shift while @events.size > policy[:max_events]
                event
              end

              def simulate(event, confidence: nil, **)
                log.debug("[mirror] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                resonance = compute_resonance_for(event: event, boost: policy[:resonance_boost])
                outcome   = derive_outcome(event)

                sim = Legion::Extensions::Agentic::Social::Mirror::Helpers::Simulation.new(
                  event_id:            event.id,
                  simulated_outcome:   outcome,
                  confidence:          confidence,
                  emotional_resonance: resonance
                )
                @simulations << sim
                @simulations.shift while @simulations.size > policy[:max_simulations]
                sim
              end

              def record_accuracy(simulation_id, accuracy)
                log.debug("[mirror] action=#{__method__} phase=start")
                sim = @simulations.find { |s| s.id == simulation_id }
                return false unless sim

                sim.accuracy_score = accuracy.to_f.clamp(0.0, 1.0)
                true
              end

              def empathic_resonance(agent_id)
                @resonance_map[agent_id].clamp(0.0, 1.0)
              end

              def boost_resonance(agent_id)
                log.debug("[mirror] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                current = @resonance_map[agent_id]
                @resonance_map[agent_id] =
                  (current + policy[:resonance_boost]).round(10).clamp(0.0, 1.0)
              end

              def decay_resonance(agent_id)
                log.debug("[mirror] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                current = @resonance_map[agent_id]
                @resonance_map[agent_id] =
                  (current - policy[:resonance_decay]).round(10).clamp(0.0, 1.0)
              end

              def decay_all_resonances
                log.debug("[mirror] action=#{__method__} phase=start")
                known_agents.each { |agent_id| decay_resonance(agent_id) }
              end

              def simulation_accuracy_for(agent_id)
                scored = simulations_for(agent_id).reject { |s| s.accuracy_score.nil? }
                return nil if scored.empty?

                scored.sum(&:accuracy_score) / scored.size.to_f
              end

              def simulations_for(agent_id)
                event_ids = events_for(agent_id).map(&:id)
                @simulations.select { |s| event_ids.include?(s.event_id) }
              end

              def events_for(agent_id)
                @events.select { |e| e.agent_id == agent_id }
              end

              def simulation_history(limit: nil, **)
                policy = Legion::Extensions::Agentic::Social.settings[:mirror]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.mirror!(policy: policy)
                limit = policy[:history_limit] if limit.nil?
                @simulations.last(limit).map(&:to_h)
              end

              def known_agents
                @resonance_map.keys
              end

              def compute_resonance_for(event:, boost:)
                base      = @resonance_map[event.agent_id]
                valence   = event.emotional_valence.abs
                resonance = (base + (valence * boost)).round(10)
                resonance.clamp(0.0, 1.0)
              end

              def derive_outcome(event)
                {
                  action_type:      event.action_type,
                  predicted_intent: infer_intent(event),
                  emotional_echo:   event.emotional_valence,
                  context_keys:     event.context.keys
                }
              end

              def infer_intent(event)
                INTENT_MAP.fetch(event.action_type, :unknown_intent)
              end
            end
          end
        end
      end
    end
  end
end
