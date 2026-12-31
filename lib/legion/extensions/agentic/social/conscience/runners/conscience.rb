# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conscience
          module Runners
            module Conscience
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              # Full moral assessment of a proposed action.
              # action: string or symbol describing what is about to happen
              # context: hash of moral context signals (harm_to_others, consent_present, etc.)
              def moral_evaluate(action:, context: {}, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = moral_store.evaluator.evaluate(action: action, context: context)
                moral_store.record_evaluation(result)

                log.debug "[conscience] action=#{action} verdict=#{result[:verdict]} " \
                          "score=#{result[:weighted_score]} dilemma=#{result[:dilemma]&.dig(:type)}"

                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} verdict=#{result[:verdict]} duration_ms=#{elapsed_ms.round(3)}")
                result
              end

              # Current moral sensitivities and consistency score
              def moral_status(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                stats = moral_store.aggregate_stats
                sensitivities = moral_store.foundation_sensitivities

                log.debug "[conscience] consistency=#{stats[:consistency_score]} " \
                          "evaluations=#{stats[:total_evaluations]}"

                reply = {
                  sensitivities: sensitivities,
                  consistency:   stats[:consistency_score],
                  stats:         stats
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} evaluations=#{stats[:total_evaluations]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # Recent moral evaluation history
              def moral_history(limit: 20, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                recent = moral_store.recent_evaluations(limit)
                log.debug "[conscience] history: #{recent.size} entries"

                reply = {
                  history: recent,
                  total:   moral_store.history.size,
                  limit:   limit
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} entries=#{recent.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # Record whether the agent actually followed or overrode its moral verdict.
              # outcome: :followed | :overridden
              def update_moral_outcome(action:, outcome:, verdict: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                effective_verdict = verdict || infer_last_verdict(action)

                moral_store.record_follow_through(effective_verdict, outcome)

                log.debug "[conscience] follow_through action=#{action} " \
                          "verdict=#{effective_verdict} outcome=#{outcome} " \
                          "consistency=#{moral_store.consistency_score}"

                reply = {
                  action:      action,
                  verdict:     effective_verdict,
                  outcome:     outcome,
                  consistency: moral_store.consistency_score
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} consistency=#{reply[:consistency]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # List unresolved moral dilemmas (cases where foundations strongly disagreed)
              def moral_dilemmas(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                open = moral_store.open_dilemmas
                log.debug "[conscience] dilemmas: #{open.size} open"

                reply = {
                  dilemmas: open,
                  count:    open.size
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # Aggregate moral reasoning stats
              def conscience_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                stats = moral_store.aggregate_stats
                log.debug '[conscience] stats'

                reply = stats.merge(
                  verdict_distribution: verdict_distribution(stats[:verdict_counts]),
                  foundation_weights:   Legion::Extensions::Agentic::Social::Conscience::Helpers::Constants::MORAL_FOUNDATIONS.transform_values { |v| v[:weight] }
                )
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conscience] action=#{__method__} evaluations=#{stats[:total_evaluations]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def moral_store
                @moral_store ||= Legion::Extensions::Agentic::Social::Conscience::Helpers::MoralStore.new
              end

              def infer_last_verdict(action)
                last = moral_store.history.reverse.find { |e| e[:action] == action }
                last ? last[:verdict] : :permitted
              end

              def verdict_distribution(verdict_counts)
                total = verdict_counts.values.sum.to_f
                return {} if total.zero?

                verdict_counts.transform_values { |count| (count / total).round(4) }
              end
            end
          end
        end
      end
    end
  end
end
