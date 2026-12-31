# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Mentalizing
          module Runners
            module Mentalizing
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def attribute_belief(agent_id:, subject:, content:, confidence: nil, depth: 0, about_agent_id: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                depth = [depth.to_i, Legion::Extensions::Agentic::Social::Mentalizing::Helpers::Constants::MAX_RECURSION_DEPTH].min
                conf  = confidence || Legion::Extensions::Agentic::Social::Mentalizing::Helpers::Constants::DEFAULT_CONFIDENCE
                belief = mental_model.attribute_belief(
                  agent_id:       agent_id,
                  subject:        subject,
                  content:        content,
                  confidence:     conf.to_f,
                  depth:          depth,
                  about_agent_id: about_agent_id
                )
                log.debug "[mentalizing] attribute agent=#{agent_id} subject=#{subject} depth=#{depth} conf=#{belief.confidence.round(2)}"
                reply = { attributed: true, belief: belief.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} attributed=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def project_belief(subject:, own_belief:, other_agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                belief = mental_model.project_self(subject: subject, own_belief: own_belief.to_f, other_agent_id: other_agent_id)
                log.debug "[mentalizing] project subject=#{subject} other=#{other_agent_id} discounted_conf=#{belief.confidence.round(2)}"
                reply = { projected: true, belief: belief.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} projected=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def check_alignment(agent_a:, agent_b:, subject:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                score = mental_model.alignment(agent_a: agent_a, agent_b: agent_b, subject: subject)
                log.debug "[mentalizing] alignment agent_a=#{agent_a} agent_b=#{agent_b} subject=#{subject} score=#{score.round(2)}"
                reply = { agent_a: agent_a, agent_b: agent_b, subject: subject, alignment: score.round(4) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} score=#{reply[:alignment]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def detect_false_belief(agent_id:, subject:, reality:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mentalizing] action=#{__method__} check=reality")
                result = mental_model.detect_false_belief(agent_id: agent_id, subject: subject, reality: reality)
                log.info "[mentalizing] false_belief_check agent=#{agent_id} subject=#{subject} false=#{result[:false_belief]}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} false_belief=#{result[:false_belief]} duration_ms=#{elapsed_ms.round(3)}")
                result
              end

              def beliefs_for_agent(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                beliefs = mental_model.beliefs_for(agent_id: agent_id)
                log.debug "[mentalizing] beliefs_for agent=#{agent_id} count=#{beliefs.size}"
                reply = { agent_id: agent_id, beliefs: beliefs.map(&:to_h), count: beliefs.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def beliefs_about_agent(about_agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                beliefs = mental_model.beliefs_about(about_agent_id: about_agent_id)
                log.debug "[mentalizing] beliefs_about about=#{about_agent_id} count=#{beliefs.size}"
                reply = { about_agent_id: about_agent_id, beliefs: beliefs.map(&:to_h), count: beliefs.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def recursive_belief_lookup(agent_id:, about_agent_id:, subject:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                belief = mental_model.recursive_belief(agent_id: agent_id, about_agent_id: about_agent_id, subject: subject)
                reply = if belief
                          log.debug "[mentalizing] recursive agent=#{agent_id} about=#{about_agent_id} subject=#{subject} found=true"
                          { found: true, belief: belief.to_h }
                        else
                          log.debug "[mentalizing] recursive agent=#{agent_id} about=#{about_agent_id} subject=#{subject} found=false"
                          { found: false, agent_id: agent_id, about_agent_id: about_agent_id, subject: subject }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} found=#{reply[:found]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_mentalizing(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                mental_model.decay_all
                log.debug "[mentalizing] decay cycle agents=#{mental_model.agent_count} beliefs=#{mental_model.belief_count}"
                reply = { decayed: true, agents: mental_model.agent_count, beliefs: mental_model.belief_count }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} agents=#{reply[:agents]} beliefs=#{reply[:beliefs]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def mentalizing_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[mentalizing] action=#{__method__} phase=start")
                reply = {
                  agents:  mental_model.agent_count,
                  beliefs: mental_model.belief_count
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[mentalizing] action=#{__method__} agents=#{reply[:agents]} beliefs=#{reply[:beliefs]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def mental_model
                @mental_model ||= Legion::Extensions::Agentic::Social::Mentalizing::Helpers::MentalModel.new
              end
            end
          end
        end
      end
    end
  end
end
