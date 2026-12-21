# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Social
        module TheoryOfMind
          module Helpers
            class AgentModel
              attr_reader :agent_id, :beliefs, :desires, :intentions,
                          :prediction_accuracy, :interaction_count, :created_at, :updated_at

              def initialize(agent_id)
                @agent_id            = agent_id
                @beliefs             = {}
                @desires             = []
                @intentions          = []
                # Until a prediction is graded, accuracy is the midpoint
                # between a correct outcome and an incorrect one.
                @prediction_accuracy = 0.5
                @interaction_count   = 0
                @created_at          = Time.now.utc
                @updated_at          = Time.now.utc
              end

              def update_belief(domain:, content:, confidence:, source: :inference, **)
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                confidence = policy[:default_belief_confidence] if confidence.nil?
                @beliefs[domain] = {
                  content:    content,
                  confidence: confidence.clamp(0.0, 1.0),
                  source:     source,
                  updated_at: Time.now.utc
                }
                trim_beliefs(limit: policy[:max_beliefs_per_agent])
                touch
              end

              def update_desire(goal:, priority: :medium, **)
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                priority = priority.to_sym if priority.is_a?(String)
                return unless policy[:desire_priorities].key?(priority)

                existing = @desires.find { |d| d[:goal] == goal }
                if existing
                  existing[:priority]    = priority
                  existing[:observed_at] = Time.now.utc
                else
                  @desires << { goal: goal, priority: priority, observed_at: Time.now.utc }
                end
                trim_desires(limit: policy[:max_desires_per_agent], priorities: policy[:desire_priorities])
                touch
              end

              def update_intention(action:, confidence: :possible, **)
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                confidence = confidence.to_sym if confidence.is_a?(String)
                return unless policy[:intention_confidence_levels].key?(confidence)

                existing = @intentions.find { |i| i[:action] == action }
                if existing
                  existing[:confidence]    = confidence
                  existing[:estimated_at]  = Time.now.utc
                else
                  @intentions << { action: action, confidence: confidence, estimated_at: Time.now.utc }
                end
                excess = @intentions.size - policy[:max_intentions_per_agent]
                @intentions.shift(excess) if excess.positive?
                touch
              end

              def belief_for(domain)
                @beliefs[domain]
              end

              def strongest_desire
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                @desires.max_by { |d| policy[:desire_priorities][d[:priority]] }
              end

              def most_likely_intention
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                @intentions.max_by { |i| policy[:intention_confidence_levels][i[:confidence]] }
              end

              def false_beliefs(known_truths)
                @beliefs.each_with_object({}) do |(domain, belief), result|
                  truth = known_truths[domain]
                  next unless truth
                  next if truth == belief[:content]

                  result[domain] = {
                    agent_believes: belief[:content],
                    actual_truth:   truth,
                    confidence:     belief[:confidence]
                  }
                end
              end

              def update_prediction_accuracy(outcome:, **)
                score = case outcome
                        when :correct           then 1.0
                        when :partially_correct then 0.5
                        when :incorrect         then 0.0
                        else return
                        end
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                alpha = policy[:prediction_alpha]
                @prediction_accuracy = (@prediction_accuracy * (1.0 - alpha)) + (score * alpha)
                @interaction_count += 1
                touch
              end

              def decay_beliefs
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                @beliefs.each do |domain, belief|
                  belief[:confidence] -= policy[:belief_decay_rate]
                  @beliefs.delete(domain) if belief[:confidence] < policy[:confidence_threshold]
                end
              end

              def perspective
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                {
                  knowledge:       @beliefs.transform_values { |b| b[:content] },
                  goals:           @desires.map { |d| d[:goal] },
                  emotional_state: infer_emotional_state(threshold: policy[:critical_desires_for_stress]),
                  constraints:     infer_constraints(threshold: policy[:uncertainty_threshold]),
                  recent_actions:  @intentions.last(policy[:recent_actions_limit]).map { |i| i[:action] }
                }
              end

              def to_h
                {
                  agent_id:            @agent_id,
                  belief_count:        @beliefs.size,
                  desire_count:        @desires.size,
                  intention_count:     @intentions.size,
                  prediction_accuracy: @prediction_accuracy.round(4),
                  interaction_count:   @interaction_count,
                  strongest_desire:    strongest_desire&.dig(:goal),
                  likely_action:       most_likely_intention&.dig(:action)
                }
              end

              private

              def touch
                @updated_at = Time.now.utc
              end

              def infer_emotional_state(threshold:)
                return :unknown if @beliefs.empty? && @desires.empty?

                conflict_count = @desires.count { |d| d[:priority] == :critical }
                return :stressed if conflict_count >= threshold

                :stable
              end

              def infer_constraints(threshold:)
                low_confidence = @beliefs.count { |_, b| b[:confidence] < threshold }
                { uncertain_domains: low_confidence, total_beliefs: @beliefs.size }
              end

              def trim_beliefs(limit:)
                excess = @beliefs.size - limit
                return unless excess.positive?

                weakest = @beliefs.keys.min_by(excess) { |key| @beliefs[key][:confidence] }
                weakest.each { |key| @beliefs.delete(key) }
              end

              def trim_desires(limit:, priorities:)
                return if @desires.size <= limit

                @desires.sort_by! { |desire| -priorities[desire[:priority]] }
                @desires.slice!(limit..)
              end
            end
          end
        end
      end
    end
  end
end
