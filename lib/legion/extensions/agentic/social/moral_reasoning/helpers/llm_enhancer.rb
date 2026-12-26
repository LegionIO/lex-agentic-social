# frozen_string_literal: true

require 'timeout'
require 'legion/llm'
require 'legion/extensions/agentic/social/moral_reasoning/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          module Helpers
            module LlmEnhancer
              SYSTEM_PROMPT = <<~PROMPT
                You are the moral reasoning engine for an autonomous AI agent built on LegionIO.
                You apply ethical frameworks to evaluate actions and resolve dilemmas.
                Be rigorous, analytical, and fair. Consider multiple perspectives.
                Output structured reasoning, not opinions. Be concise.
              PROMPT

              extend Legion::LLM::Helper

              module_function

              def evaluate_action(action:, description:, foundations:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless llm_connected?
                  log.debug("[moral_reasoning] inference skipped action=#{__method__} reason=unavailable")
                  return
                end
                log.debug("[moral_reasoning] inference action=#{__method__} tools=false")

                prompt = build_evaluate_action_prompt(action: action, description: description, foundations: foundations)
                log.unknown("action=gaia_llm_call source=lex-agentic-social operation=#{__method__} api=chat " \
                            "input_bytes=#{prompt.bytesize} system_bytes=#{SYSTEM_PROMPT.bytesize} foundation_count=#{foundations.size}")
                response = llm_chat(
                  message: prompt, system: SYSTEM_PROMPT,
                  caller: { extension: 'lex-agentic-social', mode: :moral_reasoning },
                  debate: false, tools: [], tool_choice: { mode: :none }
                )
                unless completed?(response: response)
                  log.warn("[moral_reasoning] inference action=#{__method__} reason=incomplete_response")
                  return
                end

                result = parse_evaluate_action_response(text: response.message[:content])
                duration = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                if result
                  log.info("[moral_reasoning] inference action=#{__method__} result=parsed duration_ms=#{duration.round(3)}")
                else
                  log.warn("[moral_reasoning] inference action=#{__method__} reason=invalid_output duration_ms=#{duration.round(3)}")
                end
                result
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: :evaluate_action)
                nil
              end

              def resolve_dilemma(dilemma_description:, options:, framework:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless llm_connected?
                  log.debug("[moral_reasoning] inference skipped action=#{__method__} reason=unavailable")
                  return
                end
                log.debug("[moral_reasoning] inference action=#{__method__} tools=false")

                prompt = build_resolve_dilemma_prompt(dilemma_description: dilemma_description, options: options, framework: framework)
                log.unknown("action=gaia_llm_call source=lex-agentic-social operation=#{__method__} api=chat " \
                            "input_bytes=#{prompt.bytesize} system_bytes=#{SYSTEM_PROMPT.bytesize} option_count=#{options.size}")
                response = llm_chat(
                  message: prompt, system: SYSTEM_PROMPT,
                  caller: { extension: 'lex-agentic-social', mode: :moral_reasoning },
                  debate: false, tools: [], tool_choice: { mode: :none }
                )
                unless completed?(response: response)
                  log.warn("[moral_reasoning] inference action=#{__method__} reason=incomplete_response")
                  return
                end

                result = parse_resolve_dilemma_response(text: response.message[:content], options: options)
                duration = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                if result
                  log.info("[moral_reasoning] inference action=#{__method__} result=parsed duration_ms=#{duration.round(3)}")
                else
                  log.warn("[moral_reasoning] inference action=#{__method__} reason=invalid_output duration_ms=#{duration.round(3)}")
                end
                result
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: :resolve_dilemma)
                nil
              end

              def completed?(response:, **)
                response.is_a?(Legion::LLM::Inference::Response) && response.tools == [] &&
                  response.stop.is_a?(Hash) && %i[end_turn stop_sequence].include?(response.stop[:reason]) &&
                  response.message.is_a?(Hash) && response.message[:role] == :assistant
              end
              private_class_method :completed?

              def build_evaluate_action_prompt(action:, description:, foundations:)
                foundation_lines = foundations.map { |name, strength| "  #{name}: #{strength.round(3)}" }.join("\n")
                desc = description.to_s.empty? ? 'no description' : description
                <<~PROMPT
                  Evaluate this action using moral foundations theory.

                  ACTION: #{action}
                  DESCRIPTION: #{desc}

                  Current foundation strengths:
                  #{foundation_lines}

                  For each foundation, estimate the moral impact of this action (-1.0 to 1.0).
                  Negative = harmful to that foundation, Positive = reinforces that foundation.

                  Format EXACTLY as:
                  REASONING: <1-2 paragraph analysis>
                  IMPACT: care=<float> | fairness=<float> | loyalty=<float> | authority=<float> | sanctity=<float> | liberty=<float>
                PROMPT
              end
              private_class_method :build_evaluate_action_prompt

              def parse_evaluate_action_response(text:, **)
                return unless text.is_a?(String) && text.valid_encoding?

                reasoning_match = text.match(/REASONING:\s*(.+?)(?=\nIMPACT:|\z)/im)
                impact_match    = text.match(/IMPACT:\s*(.+)/i)
                return nil unless reasoning_match && impact_match

                foundation_impacts = parse_impact_string(impact_str: impact_match.captures.first.strip)
                return nil if foundation_impacts.empty?

                { reasoning: reasoning_match.captures.first.strip, foundation_impacts: foundation_impacts }
              end
              private_class_method :parse_evaluate_action_response

              def parse_impact_string(impact_str:, **)
                impact_str.split('|').each_with_object({}) do |pair, hash|
                  name, value = pair.strip.split('=', 2)
                  foundation = name&.strip&.to_sym
                  next unless Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::MORAL_FOUNDATIONS.include?(foundation)

                  impact = Float(value, exception: false)
                  hash[foundation] = impact.clamp(-1.0, 1.0) if impact&.finite?
                end
              end
              private_class_method :parse_impact_string

              def build_resolve_dilemma_prompt(dilemma_description:, options:, framework:)
                option_lines = options.map do |opt|
                  foundations_str = opt.fetch(:foundations, []).join(', ')
                  "- #{opt[:id] || opt[:action]}: #{opt[:description]} (foundations: #{foundations_str})"
                end.join("\n")
                <<~PROMPT
                  Resolve this moral dilemma using the #{framework} ethical framework.

                  DILEMMA: #{dilemma_description}

                  OPTIONS:
                  #{option_lines}

                  Apply #{framework} reasoning to select the best option.

                  Format EXACTLY as:
                  CHOSEN: <option label>
                  CONFIDENCE: <0.0-1.0>
                  REASONING: <1-2 paragraph justification using the specified framework>
                PROMPT
              end
              private_class_method :build_resolve_dilemma_prompt

              def parse_resolve_dilemma_response(text:, options:, **)
                return unless text.is_a?(String) && text.valid_encoding?

                chosen_match     = text.match(/CHOSEN:\s*(.+)/i)
                confidence_match = text.match(/CONFIDENCE:[ \t]*(.+)/i)
                reasoning_match  = text.match(/REASONING:\s*(.+)/im)
                return nil unless chosen_match && confidence_match && reasoning_match

                chosen = chosen_match.captures.first.strip
                return unless options.any? { |option| (option[:id] || option[:action]).to_s == chosen }

                confidence = Float(confidence_match.captures.first.strip, exception: false)
                return unless confidence&.finite?

                {
                  chosen_option: chosen,
                  confidence:    confidence.clamp(0.0, 1.0),
                  reasoning:     reasoning_match.captures.first.strip
                }
              end
              private_class_method :parse_resolve_dilemma_response
            end
          end
        end
      end
    end
  end
end
