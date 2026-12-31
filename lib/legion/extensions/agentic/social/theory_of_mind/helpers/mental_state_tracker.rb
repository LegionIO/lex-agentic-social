# frozen_string_literal: true

require 'time'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/snapshot_subject'
require 'securerandom'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/constants'
require 'legion/extensions/agentic/social/theory_of_mind/helpers/agent_model'

module Legion
  module Extensions
    module Agentic
      module Social
        module TheoryOfMind
          module Helpers
            class MentalStateTracker
              include Legion::Logging::Helper

              attr_reader :agent_models, :prediction_log

              def initialize(**)
                @agent_models = {}
                @prediction_log = []
                @prediction_mutex = Mutex.new
                @dirty = false
              end

              def dirty?
                @dirty
              end

              def mark_clean!
                @dirty = false
                self
              end

              def to_apollo_entries(**)
                @agent_models.filter_map do |agent_id, model|
                  attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                    identity: agent_id, prefix: %w[theory_of_mind agent_model], private_data: true
                  )
                  next unless attributes

                  content = Legion::JSON.dump({
                                                agent_id:   agent_id.to_s,
                                                beliefs:    serialize_beliefs(model.beliefs),
                                                desires:    model.desires,
                                                intentions: model.intentions
                                              })
                  attributes.merge(content: content)
                end
              end

              def from_apollo(store:, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                result = store.query(text: 'theory_of_mind agent_model', tags: %w[theory_of_mind agent_model])
                return false unless result[:success] && result[:results]&.any?

                result[:results].each { |entry| restore_from_entry(entry) }
                true
              rescue IOError, SystemCallError => e
                error = IOError.new('Unable to restore mental state')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_mental_state, source_class: e.class.name)
                false
              end

              def model_for(agent_id)
                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                @prediction_mutex.synchronize do
                  @agent_models[agent_id] ||= Legion::Extensions::Agentic::Social::TheoryOfMind::Helpers::AgentModel.new(agent_id)
                  trim_models(limit: policy[:max_agent_models], keep: agent_id)
                  @agent_models[agent_id]
                end
              end

              def update_belief(agent_id:, domain:, content:, confidence:, source: :inference, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                model = model_for(agent_id)
                model.update_belief(domain: domain, content: content, confidence: confidence, source: source)
                @dirty = true
              end

              def update_desire(agent_id:, goal:, priority: :medium, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                model = model_for(agent_id)
                model.update_desire(goal: goal, priority: priority)
                @dirty = true
              end

              def infer_intention(agent_id:, action:, confidence: :possible, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                model = model_for(agent_id)
                model.update_intention(action: action, confidence: confidence)
                @dirty = true
              end

              def predict_behavior(agent_id:, context: {}, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                model = @agent_models[agent_id]
                return nil unless model

                intention = model.most_likely_intention
                desire    = model.strongest_desire

                prediction = {
                  prediction_id:      SecureRandom.uuid.freeze,
                  agent_id:           agent_id,
                  predicted_action:   intention&.dig(:action),
                  action_confidence:  intention&.dig(:confidence),
                  underlying_desire:  desire&.dig(:goal),
                  context_considered: context.keys,
                  model_accuracy:     model.prediction_accuracy.round(4),
                  interactions_seen:  model.interaction_count
                }

                policy = Legion::Extensions::Agentic::Social.settings[:theory_of_mind]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.theory_of_mind!(policy: policy)
                limit = policy[:prediction_history]
                @prediction_mutex.synchronize do
                  @prediction_log << prediction.merge(predicted_at: Time.now.utc)
                  @prediction_log.shift while @prediction_log.size > limit
                end

                prediction
              end

              def record_prediction_outcome(agent_id:, outcome:, prediction_id: nil, **)
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                return if prediction_id.to_s.empty?

                grade = %i[correct incorrect partially_correct].find { |value| value == outcome || value.to_s == outcome }
                return unless grade

                @prediction_mutex.synchronize do
                  model = @agent_models[agent_id]
                  return unless model

                  prediction = @prediction_log.find do |item|
                    item[:prediction_id] == prediction_id && item[:agent_id] == agent_id && !item[:outcome]
                  end
                  return unless prediction && prediction[:predicted_action]

                  model.update_prediction_accuracy(outcome: grade)
                  prediction[:outcome] = grade
                  @dirty = true
                end
              end

              def false_belief_check(agent_id:, known_truths:)
                model = @agent_models[agent_id]
                return nil unless model

                model.false_beliefs(known_truths)
              end

              def perspective_take(agent_id:)
                model = @agent_models[agent_id]
                return nil unless model

                model.perspective
              end

              def compare_agents(agent_ids:)
                models = agent_ids.filter_map { |id| @agent_models[id] }
                return nil if models.empty?

                {
                  agents:            models.map(&:to_h),
                  shared_beliefs:    find_shared_beliefs(models),
                  conflicting_goals: find_conflicting_goals(models),
                  interaction_gap:   interaction_gap(models)
                }
              end

              def pending_prediction(agent_id:, **)
                @prediction_mutex.synchronize do
                  @prediction_log.reverse_each.find { |p| p[:agent_id] == agent_id && !p[:outcome] }&.dup
                end
              end

              def decay_all
                log.debug("[theory_of_mind] action=#{__method__} phase=start")
                @agent_models.each_value(&:decay_beliefs)
                @agent_models.reject! { |_, m| m.beliefs.empty? && m.desires.empty? && m.intentions.empty? }
              end

              def agents_tracked
                @agent_models.size
              end

              def total_beliefs
                @agent_models.values.sum { |m| m.beliefs.size }
              end

              def avg_prediction_accuracy
                return 0.0 if @agent_models.empty?

                total = @agent_models.values.sum(&:prediction_accuracy)
                (total / @agent_models.size).round(4)
              end

              def to_h
                {
                  agents_tracked:          agents_tracked,
                  total_beliefs:           total_beliefs,
                  avg_prediction_accuracy: avg_prediction_accuracy,
                  prediction_log_size:     @prediction_log.size
                }
              end

              def find_shared_beliefs(models)
                return [] if models.size < 2

                domains = models.map { |m| m.beliefs.keys }
                shared  = domains.reduce(:&) || []
                shared.map do |domain|
                  values = models.map { |m| m.belief_for(domain)[:content] }
                  { domain: domain, values: values, consensus: values.uniq.size == 1 }
                end
              end

              def find_conflicting_goals(models)
                return [] if models.size < 2

                all_goals = models.flat_map { |m| m.desires.map { |d| { agent: m.agent_id, goal: d[:goal], priority: d[:priority] } } }
                goal_groups = all_goals.group_by { |g| g[:goal] }
                goal_groups.select { |_, entries| entries.size > 1 }.map do |goal, entries|
                  { goal: goal, agents: entries.map { |e| e[:agent] } }
                end
              end

              def interaction_gap(models)
                counts = models.map(&:interaction_count)
                return 0 if counts.empty?

                counts.max - counts.min
              end

              def trim_models(limit:, keep:)
                excess = @agent_models.size - limit
                return unless excess.positive?

                oldest = (@agent_models.keys - [keep]).min_by(excess) { |key| @agent_models[key].updated_at }
                oldest.each { |key| @agent_models.delete(key) }
                @prediction_log.reject! { |item| oldest.include?(item[:agent_id]) }
              end

              def serialize_beliefs(beliefs)
                beliefs.transform_keys(&:to_s).transform_values do |b|
                  b.merge(updated_at: b[:updated_at]&.iso8601)
                end
              end

              def restore_from_entry(entry)
                return unless entry.is_a?(Hash) && entry[:content].is_a?(String)

                data = Legion::JSON.load(entry[:content])
                return unless data.is_a?(Hash)

                agent_id = data[:agent_id]
                return unless agent_id

                model = model_for(agent_id)
                restore_beliefs(model, data[:beliefs] || {})
                restore_desires(model, data[:desires] || [])
                restore_intentions(model, data[:intentions] || [])
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Invalid private mental state')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :decode_mental_state)
                nil
              end

              def restore_beliefs(model, beliefs_data)
                return unless beliefs_data.is_a?(Hash)

                beliefs_data.each do |domain, belief|
                  next unless belief.is_a?(Hash) && belief[:confidence].is_a?(Numeric)

                  model.update_belief(
                    domain:     domain.to_sym,
                    content:    belief[:content],
                    confidence: belief[:confidence].to_f,
                    source:     (belief[:source] || :restored).to_sym
                  )
                end
              end

              def restore_desires(model, desires_data)
                return unless desires_data.is_a?(Array)

                desires_data.each do |desire|
                  next unless desire.is_a?(Hash)

                  model.update_desire(
                    goal:     desire[:goal],
                    priority: (desire[:priority] || :medium).to_sym
                  )
                end
              end

              def restore_intentions(model, intentions_data)
                return unless intentions_data.is_a?(Array)

                intentions_data.each do |intention|
                  next unless intention.is_a?(Hash) && intention[:action].is_a?(String)

                  model.update_intention(
                    action:     intention[:action].to_sym,
                    confidence: (intention[:confidence] || :possible).to_sym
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
