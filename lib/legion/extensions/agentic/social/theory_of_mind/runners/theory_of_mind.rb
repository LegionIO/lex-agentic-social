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
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[theory_of_mind] action=#{__method__} observations=#{human_observations.is_a?(Array) ? human_observations.size : :invalid}")
                extract_social_observations(tick_results)
                extract_mesh_observations(tick_results)
                process_tom_human_observations(human_observations, identity: identity)
                tracker.decay_all

                log.debug "[tom] agents=#{tracker.agents_tracked} " \
                          "beliefs=#{tracker.total_beliefs} accuracy=#{tracker.avg_prediction_accuracy}"

                reply = tracker.to_h
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} agents=#{tracker.agents_tracked} beliefs=#{tracker.total_beliefs} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def observe_agent(agent_id:, observations: {}, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                apply_belief_observation(agent_id, observations)
                apply_desire_observation(agent_id, observations)
                apply_intention_observation(agent_id, observations)

                log.debug "[tom] observed agent=#{agent_id}"
                reply = { success: true, model: tracker.model_for(agent_id).to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} observed=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def predict_behavior(agent_id:, context: {}, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                prediction = tracker.predict_behavior(agent_id: agent_id, context: context)
                unless prediction
                  log.warn("[theory_of_mind] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                log.debug "[tom] predicted action for #{agent_id}: #{prediction[:predicted_action]}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} predicted=true duration_ms=#{elapsed_ms.round(3)}")
                prediction
              end

              def record_outcome(agent_id:, outcome:, prediction_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless tracker.agent_models.key?(agent_id)
                  log.warn("[theory_of_mind] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                result = tracker.record_prediction_outcome(agent_id: agent_id, prediction_id: prediction_id, outcome: outcome)
                unless result
                  log.warn("[theory_of_mind] action=#{__method__} reason=unmatched_prediction_or_invalid_outcome")
                  return { error: 'unmatched prediction or invalid outcome' }
                end

                log.debug '[tom] prediction outcome recorded'
                reply = { success: true, accuracy: tracker.model_for(agent_id).prediction_accuracy.round(4) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} accuracy=#{reply[:accuracy]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def check_false_beliefs(agent_id:, known_truths:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                false_beliefs = tracker.false_belief_check(agent_id: agent_id, known_truths: known_truths)
                unless false_beliefs
                  log.warn("[theory_of_mind] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                log.debug "[tom] false beliefs for #{agent_id}: #{false_beliefs.size}"
                reply = { agent_id: agent_id, false_beliefs: false_beliefs, count: false_beliefs.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def perspective_take(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                perspective = tracker.perspective_take(agent_id: agent_id)
                unless perspective
                  log.warn("[theory_of_mind] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                log.debug "[tom] perspective for #{agent_id}"
                reply = { agent_id: agent_id, perspective: perspective }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} found=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def compare_agents(agent_ids:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                comparison = tracker.compare_agents(agent_ids: agent_ids)
                unless comparison
                  log.warn("[theory_of_mind] action=#{__method__} reason=no_matching_agents")
                  return { error: 'no matching agents' }
                end

                log.debug "[tom] comparing #{agent_ids.size} agents"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} requested=#{agent_ids.size} duration_ms=#{elapsed_ms.round(3)}")
                comparison
              end

              def mental_state(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                model = tracker.agent_models[agent_id]
                unless model
                  log.warn("[theory_of_mind] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                reply = {
                  agent_id:    agent_id,
                  beliefs:     model.beliefs.transform_values { |b| { content: b[:content], confidence: b[:confidence].round(4) } },
                  desires:     model.desires,
                  intentions:  model.intentions,
                  accuracy:    model.prediction_accuracy.round(4),
                  perspective: model.perspective
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} beliefs=#{reply[:beliefs].size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def tom_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[tom] stats'
                reply = tracker.to_h.merge(
                  models: tracker.agent_models.transform_values(&:to_h)
                )
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[theory_of_mind] action=#{__method__} agents=#{reply[:agents_tracked]} beliefs=#{reply[:total_beliefs]} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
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
                  confidence: obs[:confidence],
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

              def extract_social_observations(tick_results)
                social = tick_results.dig(:social_cognition, :reputation_updates)
                return unless social.is_a?(Array)

                social.each do |update|
                  tracker.update_belief(
                    agent_id:   update[:agent_id],
                    domain:     :social_standing,
                    content:    update[:standing],
                    confidence: update[:composite],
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
