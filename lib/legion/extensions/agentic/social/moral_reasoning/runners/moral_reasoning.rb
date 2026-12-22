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
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[moral_reasoning] action=#{__method__} description=#{!description.nil?}")
                log.debug "[moral_reasoning] evaluate_action: domain=#{domain}"
                analysis = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::LlmEnhancer.evaluate_action(
                  action:      action,
                  description: description.to_s,
                  foundations: engine.foundation_profile.transform_values { |foundation| foundation[:weight] }
                )
                result = engine.evaluate_action(action: action, affected_foundations: affected_foundations, domain: domain)
                unless analysis
                  elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                  log.info("[moral_reasoning] action=#{__method__} source=mechanical duration_ms=#{elapsed_ms.round(3)}")
                  return result.merge(success: true, source: :mechanical)
                end

                reply = result.merge(success: true, source: :llm, reasoning: analysis[:reasoning], foundation_impacts: analysis[:foundation_impacts])
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} source=llm duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def pose_moral_dilemma(description:, options:, domain: :general, severity: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[moral_reasoning] action=#{__method__} custom_severity=#{!severity.nil?}")
                log.info "[moral_reasoning] pose_dilemma: domain=#{domain}"
                reply = engine.pose_dilemma(description: description, options: options, domain: domain, severity: severity)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[moral_reasoning] action=#{__method__} reason=#{reply[:reason]}") unless reply[:success]
                log.info("[moral_reasoning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def resolve_moral_dilemma(dilemma_id:, option_id:, reasoning:, framework:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[moral_reasoning] action=#{__method__} check=option")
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
                unless result[:success] && analysis
                  elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                  if result[:success]
                    log.info("[moral_reasoning] action=#{__method__} source=mechanical duration_ms=#{elapsed_ms.round(3)}")
                  else
                    log.warn("[moral_reasoning] action=#{__method__} reason=#{result[:reason]} duration_ms=#{elapsed_ms.round(3)}")
                  end
                  return result
                end

                reply = result.merge(source: :llm, llm_chosen: analysis[:chosen_option], llm_confidence: analysis[:confidence])
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} source=llm duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def apply_ethical_framework(dilemma_id:, framework:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[moral_reasoning] apply_framework: id=#{dilemma_id} framework=#{framework}"
                reply = engine.apply_framework(dilemma_id: dilemma_id, framework: framework)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[moral_reasoning] action=#{__method__} reason=#{reply[:reason]}") unless reply[:success]
                log.info("[moral_reasoning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def add_moral_principle(name:, description:, foundation:, weight: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[moral_reasoning] action=#{__method__} custom_weight=#{!weight.nil?}")
                log.info "[moral_reasoning] add_principle: name=#{name} foundation=#{foundation}"
                reply = engine.add_principle(name: name, description: description, foundation: foundation, weight: weight)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[moral_reasoning] action=#{__method__} reason=#{reply[:reason]}") unless reply[:success]
                log.info("[moral_reasoning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def check_moral_development(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[moral_reasoning] check_moral_development'
                result = engine.moral_development
                reply = { success: true }.merge(result)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} advanced=#{reply[:advanced]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def moral_foundation_profile(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[moral_reasoning] foundation_profile'
                reply = { success: true, foundations: engine.foundation_profile }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} foundations=#{reply[:foundations].size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def moral_stage_info(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[moral_reasoning] stage_info'
                reply = { success: true }.merge(engine.stage_info)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} result=complete duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_moral_reasoning(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[moral_reasoning] decay_all'
                engine.decay_all
                reply = { success: true, foundations: engine.foundation_profile }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} foundations=#{reply[:foundations].size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def moral_reasoning_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[moral_reasoning] stats'
                reply = { success: true }.merge(engine.to_h)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[moral_reasoning] action=#{__method__} dilemmas=#{reply[:total_dilemmas]} duration_ms=#{elapsed_ms.round(3)}")
                reply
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
