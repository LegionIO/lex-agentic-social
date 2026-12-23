# frozen_string_literal: true

require 'timeout'
require 'legion/llm'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          module Helpers
            module LlmEnhancer
              SYSTEM_PROMPT = <<~PROMPT
                You are the conflict mediation processor for an autonomous AI agent built on LegionIO.
                You analyze disagreements between the agent and human partners, then suggest resolution approaches.
                Be neutral, constructive, and specific. Focus on finding common ground and actionable next steps.
                Do not take sides. Identify the underlying needs behind each position.
              PROMPT

              extend Legion::LLM::Helper

              module_function

              def suggest_resolution(description:, severity:, exchanges:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless llm_connected?
                  log.debug("[conflict] inference skipped action=#{__method__} reason=unavailable")
                  return
                end
                log.debug("[conflict] inference action=#{__method__} tools=false")

                prompt = build_suggest_resolution_prompt(description: description, severity: severity, exchanges: exchanges)
                log.unknown("action=gaia_llm_call source=lex-agentic-social operation=#{__method__} api=chat " \
                            "input_bytes=#{prompt.bytesize} system_bytes=#{SYSTEM_PROMPT.bytesize} exchange_count=#{exchanges.size}")
                response = llm_chat(
                  message: prompt, system: SYSTEM_PROMPT,
                  caller: { extension: 'lex-agentic-social', mode: :conflict },
                  debate: false, tools: [], tool_choice: { mode: :none }
                )
                unless completed?(response: response)
                  log.warn("[conflict] inference action=#{__method__} reason=incomplete_response")
                  return
                end

                result = parse_suggest_resolution_response(text: response.message[:content])
                duration = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                if result
                  log.info("[conflict] inference action=#{__method__} result=parsed duration_ms=#{duration.round(3)}")
                else
                  log.warn("[conflict] inference action=#{__method__} reason=invalid_output duration_ms=#{duration.round(3)}")
                end
                result
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: :suggest_resolution)
                nil
              end

              def analyze_stale_conflict(description:, severity:, age_hours:, exchange_count:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless llm_connected?
                  log.debug("[conflict] inference skipped action=#{__method__} reason=unavailable")
                  return
                end
                log.debug("[conflict] inference action=#{__method__} tools=false")

                prompt = build_analyze_stale_conflict_prompt(
                  description:    description,
                  severity:       severity,
                  age_hours:      age_hours,
                  exchange_count: exchange_count
                )
                log.unknown("action=gaia_llm_call source=lex-agentic-social operation=#{__method__} api=chat " \
                            "input_bytes=#{prompt.bytesize} system_bytes=#{SYSTEM_PROMPT.bytesize} exchange_count=#{exchange_count}")
                response = llm_chat(
                  message: prompt, system: SYSTEM_PROMPT,
                  caller: { extension: 'lex-agentic-social', mode: :conflict },
                  debate: false, tools: [], tool_choice: { mode: :none }
                )
                unless completed?(response: response)
                  log.warn("[conflict] inference action=#{__method__} reason=incomplete_response")
                  return
                end

                result = parse_analyze_stale_conflict_response(text: response.message[:content])
                duration = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                if result
                  log.info("[conflict] inference action=#{__method__} result=parsed duration_ms=#{duration.round(3)}")
                else
                  log.warn("[conflict] inference action=#{__method__} reason=invalid_output duration_ms=#{duration.round(3)}")
                end
                result
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: :analyze_stale_conflict)
                nil
              end

              def completed?(response:, **)
                response.is_a?(Legion::LLM::Inference::Response) && response.tools == [] &&
                  response.stop.is_a?(Hash) && %i[end_turn stop_sequence].include?(response.stop[:reason]) &&
                  response.message.is_a?(Hash) && response.message[:role] == :assistant
              end
              private_class_method :completed?

              def build_suggest_resolution_prompt(description:, severity:, exchanges:)
                exchange_lines = exchanges.map { |e| "[#{e[:speaker]}]: #{e[:message]}" }.join("\n")

                <<~PROMPT
                  Analyze this conflict and suggest a resolution.

                  DESCRIPTION: #{description}
                  SEVERITY: #{severity}
                  EXCHANGE HISTORY (#{exchanges.size} exchanges):
                  #{exchange_lines}

                  Suggest a constructive resolution approach.

                  Format EXACTLY as:
                  OUTCOME: resolved | deferred | escalated
                  NOTES: <2-3 sentences describing the resolution approach and next steps>
                PROMPT
              end
              private_class_method :build_suggest_resolution_prompt

              def parse_suggest_resolution_response(text:, **)
                return unless text.is_a?(String) && text.valid_encoding?

                outcome_match = text.match(/OUTCOME:\s*(resolved|deferred|escalated)/i)
                notes_match   = text.match(/NOTES:\s*(.+)/im)

                return nil unless outcome_match && notes_match

                outcome = outcome_match.captures.first.strip.downcase.to_sym
                notes   = notes_match.captures.first.strip

                { resolution_notes: notes, suggested_outcome: outcome }
              end
              private_class_method :parse_suggest_resolution_response

              def build_analyze_stale_conflict_prompt(description:, severity:, age_hours:, exchange_count:)
                <<~PROMPT
                  A conflict has been unresolved for #{age_hours.round(1)} hours with #{exchange_count} exchanges.

                  DESCRIPTION: #{description}
                  SEVERITY: #{severity}

                  Recommend how to proceed with this stale conflict.

                  Format EXACTLY as:
                  RECOMMENDATION: escalate | retry | close
                  ANALYSIS: <2-3 sentences explaining the recommendation>
                PROMPT
              end
              private_class_method :build_analyze_stale_conflict_prompt

              def parse_analyze_stale_conflict_response(text:, **)
                return unless text.is_a?(String) && text.valid_encoding?

                rec_match      = text.match(/RECOMMENDATION:\s*(escalate|retry|close)/i)
                analysis_match = text.match(/ANALYSIS:\s*(.+)/im)

                return nil unless rec_match && analysis_match

                recommendation = rec_match.captures.first.strip.downcase.to_sym
                analysis       = analysis_match.captures.first.strip

                { analysis: analysis, recommendation: recommendation }
              end
              private_class_method :parse_analyze_stale_conflict_response
            end
          end
        end
      end
    end
  end
end
