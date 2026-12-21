# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/mental_state_tracker'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module TheoryOfMind
          module Runners
            module TheoryOfMind
              extend self
              include Legion::Logging::Helper

              def update_theory_of_mind(tick_results: {}, human_observations: [], identity: nil, **)
                extract_social_observations(tick_results)
                extract_mesh_observations(tick_results)
                process_tom_human_observations(human_observations, identity: identity)
                tracker.decay_all

                log.debug "[tom] agents=#{tracker.agents_tracked} " \
                          "beliefs=#{tracker.total_beliefs} accuracy=#{tracker.avg_prediction_accuracy}"

                tracker.to_h
              end

              def observe_agent(agent_id:, observations: {}, **)
                apply_belief_observation(agent_id, observations)
                apply_desire_observation(agent_id, observations)
                apply_intention_observation(agent_id, observations)

                log.debug "[tom] observed agent=#{agent_id}"
                { success: true, model: tracker.model_for(agent_id).to_h }
              end

              def predict_behavior(agent_id:, context: {}, **)
                prediction = tracker.predict_behavior(agent_id: agent_id, context: context)
                return { error: 'unknown agent' } unless prediction

                log.debug "[tom] predicted action for #{agent_id}: #{prediction[:predicted_action]}"
                prediction
              end

              def record_outcome(agent_id:, outcome:, prediction_id: nil, **)
                return { error: 'unknown agent' } unless tracker.agent_models.key?(agent_id)

                result = tracker.record_prediction_outcome(agent_id: agent_id, prediction_id: prediction_id, outcome: outcome)
                return { error: 'unmatched prediction or invalid outcome' } unless result

                log.debug '[tom] prediction outcome recorded'
                { success: true, accuracy: tracker.model_for(agent_id).prediction_accuracy.round(4) }
              end

              def check_false_beliefs(agent_id:, known_truths:, **)
                false_beliefs = tracker.false_belief_check(agent_id: agent_id, known_truths: known_truths)
                return { error: 'unknown agent' } unless false_beliefs

                log.debug "[tom] false beliefs for #{agent_id}: #{false_beliefs.size}"
                { agent_id: agent_id, false_beliefs: false_beliefs, count: false_beliefs.size }
              end

              def perspective_take(agent_id:, **)
                perspective = tracker.perspective_take(agent_id: agent_id)
                return { error: 'unknown agent' } unless perspective

                log.debug "[tom] perspective for #{agent_id}"
                { agent_id: agent_id, perspective: perspective }
              end

              def compare_agents(agent_ids:, **)
                comparison = tracker.compare_agents(agent_ids: agent_ids)
                return { error: 'no matching agents' } unless comparison

                log.debug "[tom] comparing #{agent_ids.size} agents"
                comparison
              end

              def mental_state(agent_id:, **)
                model = tracker.agent_models[agent_id]
                return { error: 'unknown agent' } unless model

                {
                  agent_id:    agent_id,
                  beliefs:     model.beliefs.transform_values { |b| { content: b[:content], confidence: b[:confidence].round(4) } },
                  desires:     model.desires,
                  intentions:  model.intentions,
                  accuracy:    model.prediction_accuracy.round(4),
                  perspective: model.perspective
                }
              end

              def tom_stats(**)
                log.debug '[tom] stats'
                tracker.to_h.merge(
                  models: tracker.agent_models.transform_values(&:to_h)
                )
              end

              private

              def tracker
                @tracker ||= Legion::Extensions::Agentic::Social::TheoryOfMind::Helpers::MentalStateTracker.new
              end

              def apply_belief_observation(agent_id, obs)
                return unless obs[:domain] && obs[:belief]

                tracker.update_belief(
                  agent_id:   agent_id,
                  domain:     obs[:domain],
                  content:    obs[:belief],
                  confidence: obs[:confidence] || 0.5,
                  source:     obs[:source] || :inference
                )
              end

              def apply_desire_observation(agent_id, obs)
                return unless obs[:goal]

                tracker.update_desire(agent_id: agent_id, goal: obs[:goal], priority: obs[:goal_priority] || :medium)
              end

              def apply_intention_observation(agent_id, obs)
                return unless obs[:action]

                tracker.infer_intention(agent_id: agent_id, action: obs[:action], confidence: obs[:action_confidence] || :possible)
              end

              def process_tom_human_observations(human_observations, identity:)
                human_observations.each do |obs|
                  next unless obs.is_a?(Hash)

                  agent_id = obs[:identity].to_s
                  next if agent_id.strip.empty? || (identity && identity.to_s != agent_id)
                  next unless obs.fetch(:source_type, :human_direct).to_s == 'human_direct'

                  # Contact establishes that a channel was used. It says nothing
                  # about which action was taken or which channel was preferred.
                  build_communication_belief(agent_id, obs)
                  infer_engagement_intention(agent_id, obs) if obs[:direct_address]
                end
              end

              def build_communication_belief(agent_id, obs)
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                channel = obs[:channel] || :unknown
                tracker.update_belief(
                  agent_id:   agent_id,
                  domain:     :communication,
                  content:    channel,
                  confidence: policy[:observation_confidence],
                  source:     :direct_observation
                )
              end

              def infer_engagement_intention(agent_id, obs)
                confidence = obs[:bond_role] == :partner ? :certain : :likely
                tracker.infer_intention(agent_id: agent_id, action: :engage, confidence: confidence)
              end

              def extract_social_observations(tick_results)
                social = tick_results.dig(:social_cognition, :reputation_updates)
                return unless social.is_a?(Array)

                social.each do |update|
                  tracker.update_belief(
                    agent_id:   update[:agent_id],
                    domain:     :social_standing,
                    content:    update[:standing],
                    confidence: update[:composite] || 0.5,
                    source:     :direct_observation
                  )
                end
              end

              def extract_mesh_observations(tick_results)
                messages = tick_results.dig(:mesh_interface, :received_messages)
                return unless messages.is_a?(Array)

                messages.each do |msg|
                  next unless msg[:from]

                  tracker.infer_intention(
                    agent_id:   msg[:from],
                    action:     msg[:type] || :communicate,
                    confidence: :likely
                  )
                end
              end
            end
          end
        end
      end
    end
  end
end
