# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/moral_foundation'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/dilemma'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          module Helpers
            module FrameworkEvaluators
              CARE_FOUNDATIONS     = %i[care fairness sanctity].freeze
              DUTY_FOUNDATIONS     = %i[authority loyalty].freeze
              JUSTICE_FOUNDATIONS  = %i[fairness liberty].freeze
              RIGHTS_FOUNDATIONS   = %i[liberty fairness authority].freeze

              def evaluate_by_utility(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).sum { |fid| @foundations[fid]&.weight.to_f }
                end
              end

              def evaluate_by_duty(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).count { |fid| DUTY_FOUNDATIONS.include?(fid) }.to_f
                end
              end

              def evaluate_by_virtue(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).count { |fid| CARE_FOUNDATIONS.include?(fid) }.to_f
                end
              end

              def evaluate_by_care(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).count { |fid| fid == :care }.to_f
                end
              end

              def evaluate_by_justice(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).count { |fid| JUSTICE_FOUNDATIONS.include?(fid) }.to_f
                end
              end

              def evaluate_by_rights(dilemma)
                rank_options(dilemma) do |option|
                  option.fetch(:foundations, []).count { |fid| RIGHTS_FOUNDATIONS.include?(fid) }.to_f
                end
              end

              def rank_options(dilemma)
                scored = dilemma.options.map do |option|
                  score = yield(option)
                  { id: option[:id], description: option[:description], score: score }
                end
                scored.sort_by { |r| -r[:score] }
              end
            end

            class MoralEngine
              include Legion::Logging::Helper

              include Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants
              include Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::FrameworkEvaluators

              KOHLBERG_STAGE_DESCRIPTIONS = {
                obedience:        'Avoid punishment; obey authority unconditionally',
                self_interest:    'Act for direct reward; reciprocal exchange',
                conformity:       'Conform to social norms; be a good person',
                law_and_order:    'Follow rules, laws, and authority to maintain social order',
                social_contract:  'Uphold democratic principles; greatest good for greatest number',
                universal_ethics: 'Follow self-chosen universal ethical principles'
              }.freeze

              FRAMEWORK_STRATEGIES = {
                utilitarian:   :evaluate_by_utility,
                deontological: :evaluate_by_duty,
                virtue:        :evaluate_by_virtue,
                care:          :evaluate_by_care,
                justice:       :evaluate_by_justice,
                rights:        :evaluate_by_rights
              }.freeze

              attr_reader :stage, :dilemmas, :principles, :history

              def initialize
                @foundations = MORAL_FOUNDATIONS.to_h { |f| [f, Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::MoralFoundation.new(id: f)] }
                @principles  = []
                @dilemmas    = {}
                @stage       = :social_contract
                @history     = []
              end

              def evaluate_action(action:, affected_foundations:, domain: :general, **)
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                score = score_foundations(affected_foundations)
                normalized = affected_foundations.empty? ? 0.0 : score / affected_foundations.size
                add_history(type: :evaluation, action: action, domain: domain, score: normalized)
                { action: action, domain: domain, score: normalized, foundations: affected_foundations }
              end

              def pose_dilemma(description:, options:, domain: :general, severity: nil, **)
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                return { success: false, reason: :max_dilemmas_reached } if @dilemmas.size >= policy[:max_dilemmas]

                id = generate_id('dilemma')
                dilemma = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Dilemma.new(
                  id: id, description: description, options: options, domain: domain, severity: severity
                )
                @dilemmas[id] = dilemma
                { success: true, dilemma: dilemma.to_h }
              end

              def resolve_dilemma(dilemma_id:, option_id:, reasoning:, framework:, **)
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                dilemma = @dilemmas[dilemma_id]
                return { success: false, reason: :not_found } unless dilemma
                return { success: false, reason: :already_resolved } if dilemma.resolved?

                chosen = dilemma.options.find { |o| o[:id] == option_id }
                return { success: false, reason: :invalid_option } unless chosen

                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                dilemma.resolve(option_id: option_id, reasoning: reasoning, framework: framework)
                reinforce_chosen_foundations(chosen, severity: dilemma.severity)
                weaken_unchosen_foundations(options: dilemma.options, chosen_id: option_id, amount: policy[:unchosen_impact])
                add_history(type: :resolution, dilemma_id: dilemma_id, option_id: option_id,
                            framework: framework, severity: dilemma.severity)
                { success: true, dilemma: dilemma.to_h }
              end

              def apply_framework(dilemma_id:, framework:, **)
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                dilemma = @dilemmas[dilemma_id]
                return { success: false, reason: :not_found } unless dilemma
                return { success: false, reason: :unknown_framework } unless ETHICAL_FRAMEWORKS.include?(framework)

                strategy  = FRAMEWORK_STRATEGIES.fetch(framework)
                rankings  = send(strategy, dilemma)
                { success: true, dilemma_id: dilemma_id, framework: framework, rankings: rankings }
              end

              def add_principle(name:, description:, foundation:, weight: nil, **)
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                return { success: false, reason: :max_principles_reached } if @principles.size >= policy[:max_principles]
                return { success: false, reason: :unknown_foundation } unless MORAL_FOUNDATIONS.include?(foundation)

                weight = policy[:default_weight] if weight.nil?
                principle = {
                  id:          generate_id('principle'),
                  name:        name,
                  description: description,
                  foundation:  foundation,
                  weight:      weight.clamp(WEIGHT_FLOOR, WEIGHT_CEILING),
                  created_at:  Time.now.utc
                }
                @principles << principle
                { success: true, principle: principle }
              end

              def moral_development
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                resolved = resolved_dilemmas
                return { advanced: false, stage: @stage, reason: :insufficient_resolutions } if resolved.size < policy[:min_development_resolutions]

                avg_severity = resolved.sum(&:severity) / resolved.size.to_f
                complexity_met = avg_severity >= policy[:advancement_severity] && resolved.size >= policy[:min_advancement_resolutions]
                current_idx = KOHLBERG_STAGES.index(@stage)

                if complexity_met && current_idx < KOHLBERG_STAGES.size - 1
                  @stage = KOHLBERG_STAGES[current_idx + 1]
                  { advanced: true, stage: @stage, previous_stage: KOHLBERG_STAGES[current_idx] }
                else
                  { advanced: false, stage: @stage, reason: :complexity_threshold_not_met }
                end
              end

              def foundation_profile
                @foundations.transform_values(&:to_h)
              end

              def stage_info
                level = KOHLBERG_LEVELS.find { |_, stages| stages.include?(@stage) }&.first
                { stage: @stage, level: level, description: KOHLBERG_STAGE_DESCRIPTIONS.fetch(@stage, 'Unknown') }
              end

              def unresolved_dilemmas
                @dilemmas.values.reject(&:resolved?)
              end

              def resolved_dilemmas
                @dilemmas.values.select(&:resolved?)
              end

              def decay_all
                log.debug("[moral_reasoning] action=#{__method__} phase=start")
                @foundations.each_value(&:decay)
              end

              def to_h
                {
                  stage:               @stage,
                  total_dilemmas:      @dilemmas.size,
                  resolved_dilemmas:   resolved_dilemmas.size,
                  unresolved_dilemmas: unresolved_dilemmas.size,
                  principles:          @principles.size,
                  history_entries:     @history.size,
                  foundation_profile:  foundation_profile
                }
              end

              def score_foundations(affected_foundations)
                affected_foundations.sum do |fid|
                  foundation = @foundations.fetch(fid, nil)
                  next 0.0 unless foundation

                  foundation.weight * foundation.sensitivity
                end
              end

              def reinforce_chosen_foundations(chosen_option, severity:)
                chosen_option.fetch(:foundations, []).each do |fid|
                  @foundations[fid]&.reinforce(amount: severity)
                end
              end

              def weaken_unchosen_foundations(options:, chosen_id:, amount:, **)
                options.reject { |o| o[:id] == chosen_id }.each do |option|
                  option.fetch(:foundations, []).each { |fid| @foundations[fid]&.weaken(amount: amount) }
                end
              end

              def add_history(entry)
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                @history << entry.merge(timestamp: Time.now.utc)
                @history.shift(@history.size - policy[:history_limit]) if @history.size > policy[:history_limit]
              end

              def generate_id(prefix)
                "#{prefix}_#{Time.now.utc.to_f}_#{rand(1000)}"
              end
            end
          end
        end
      end
    end
  end
end
