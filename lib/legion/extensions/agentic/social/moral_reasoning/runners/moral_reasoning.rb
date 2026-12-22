# frozen_string_literal: true

require 'legion/logging/helper'
require 'legion/extensions/agentic/social/settings'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/constants'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/moral_foundation'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/dilemma'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/moral_engine'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/llm_enhancer'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          module Runners
            module MoralReasoning
              include Legion::Logging::Helper
              extend self

              def evaluate_moral_action(action:, affected_foundations:, domain: :general, description: nil, **)
                log.debug "[moral_reasoning] evaluate_action: domain=#{domain}"
                analysis = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::LlmEnhancer.evaluate_action(
                  action:      action,
                  description: description.to_s,
                  foundations: engine.foundation_profile.transform_values { |foundation| foundation[:weight] }
                )
                result = engine.evaluate_action(action: action, affected_foundations: affected_foundations, domain: domain)
                return result.merge(success: true, source: :mechanical) unless analysis

                result.merge(success: true, source: :llm, reasoning: analysis[:reasoning], foundation_impacts: analysis[:foundation_impacts])
              end

              def pose_moral_dilemma(description:, options:, domain: :general, severity: nil, **)
                log.info "[moral_reasoning] pose_dilemma: domain=#{domain}"
                engine.pose_dilemma(description: description, options: options, domain: domain, severity: severity)
              end

              def resolve_moral_dilemma(dilemma_id:, option_id:, reasoning:, framework:, **)
                log.info "[moral_reasoning] resolve_dilemma: id=#{dilemma_id} framework=#{framework}"

                dilemma = engine.dilemmas[dilemma_id]
                if dilemma && !dilemma.resolved? && dilemma.options.any? { |option| option[:id] == option_id }
                  analysis = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::LlmEnhancer.resolve_dilemma(
                    dilemma_description: dilemma.description,
                    options:             dilemma.options,
                    framework:           framework
                  )
                end
                reasoning = analysis[:reasoning] if analysis && analysis[:chosen_option].to_s == option_id.to_s
                result = engine.resolve_dilemma(dilemma_id: dilemma_id, option_id: option_id, framework: framework, reasoning: reasoning)
                return result unless result[:success] && analysis

                result.merge(source: :llm, llm_chosen: analysis[:chosen_option], llm_confidence: analysis[:confidence])
              end

              def apply_ethical_framework(dilemma_id:, framework:, **)
                log.debug "[moral_reasoning] apply_framework: id=#{dilemma_id} framework=#{framework}"
                engine.apply_framework(dilemma_id: dilemma_id, framework: framework)
              end

              def add_moral_principle(name:, description:, foundation:, weight: nil, **)
                log.info "[moral_reasoning] add_principle: name=#{name} foundation=#{foundation}"
                engine.add_principle(name: name, description: description, foundation: foundation, weight: weight)
              end

              def check_moral_development(**)
                log.debug '[moral_reasoning] check_moral_development'
                result = engine.moral_development
                { success: true }.merge(result)
              end

              def moral_foundation_profile(**)
                log.debug '[moral_reasoning] foundation_profile'
                { success: true, foundations: engine.foundation_profile }
              end

              def moral_stage_info(**)
                log.debug '[moral_reasoning] stage_info'
                { success: true }.merge(engine.stage_info)
              end

              def update_moral_reasoning(**)
                log.debug '[moral_reasoning] decay_all'
                engine.decay_all
                { success: true, foundations: engine.foundation_profile }
              end

              def moral_reasoning_stats(**)
                log.debug '[moral_reasoning] stats'
                { success: true }.merge(engine.to_h)
              end

              private

              def engine
                @engine ||= Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::MoralEngine.new
              end
            end
          end
        end
      end
    end
  end
end
