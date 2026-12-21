# frozen_string_literal: true

require 'timeout'
require 'legion/logging'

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

              extend Legion::Logging::Helper

              module_function

              # Standalone clients can run without the optional inference host.
              def available?(**)
                return false unless defined?(Legion::LLM)

                Legion::LLM.started?
              rescue IOError, SystemCallError, Timeout::Error => e
                handle_exception(e, level: :warn, operation: :llm_available)
                false
              end

              def suggest_resolution(description:, severity:, exchanges:, **)
                prompt = build_suggest_resolution_prompt(description: description, severity: severity, exchanges: exchanges)
                parse_suggest_resolution_response(llm_text(prompt: prompt, operation: :suggest_resolution))
              end

              def analyze_stale_conflict(description:, severity:, age_hours:, exchange_count:, **)
                prompt = build_analyze_stale_conflict_prompt(
                  description:    description,
                  severity:       severity,
                  age_hours:      age_hours,
                  exchange_count: exchange_count
                )
                parse_analyze_stale_conflict_response(llm_text(prompt: prompt, operation: :analyze_stale_conflict))
              end

              def llm_text(prompt:, operation:)
                return unless defined?(Legion::LLM)

                response = Legion::LLM.chat(
                  message: [
                    { role: 'system', content: SYSTEM_PROMPT },
                    { role: 'user', content: prompt }
                  ],
                  caller:  { extension: 'lex-agentic-social', mode: :conflict }
                )
                response&.message&.dig(:content)
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: operation)
                nil
              end
              private_class_method :llm_text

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

              def parse_suggest_resolution_response(text)
                return unless text.is_a?(String)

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

              def parse_analyze_stale_conflict_response(text)
                return unless text.is_a?(String)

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
