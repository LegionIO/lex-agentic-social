# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module JointAttention
          module Runners
            module JointAttention
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def create_attention_target(name:, domain:, creator:, priority: 0.5, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                target = joint_focus_manager.create_target(name: name, domain: domain, priority: priority, creator: creator)
                log.debug "[joint_attention] create_target: name=#{name} domain=#{domain} priority=#{priority} " \
                          "creator=#{creator} id=#{target.id}"
                reply = { success: true, target: target.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[joint_attention] action=#{__method__} created=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def join_attention(target_id:, agent_id:, gaze: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = joint_focus_manager.join_target(target_id: target_id, agent_id: agent_id, gaze: gaze)
                log.debug "[joint_attention] join: target_id=#{target_id} agent_id=#{agent_id} gaze=#{gaze} result=#{result}"
                reply = { success: %i[joined already_attending].include?(result), result: result, target_id: target_id, agent_id: agent_id }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[joint_attention] action=#{__method__} reason=#{result}") unless reply[:success]
                log.info("[joint_attention] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def leave_attention(target_id:, agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = joint_focus_manager.leave_target(target_id: target_id, agent_id: agent_id)
                log.debug "[joint_attention] leave: target_id=#{target_id} agent_id=#{agent_id} result=#{result}"
                reply = { success: result == :removed, result: result, target_id: target_id, agent_id: agent_id }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[joint_attention] action=#{__method__} reason=#{result}") unless reply[:success]
                log.info("[joint_attention] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def direct_attention(from_agent:, to_agent:, target_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = joint_focus_manager.direct_attention(from_agent: from_agent, to_agent: to_agent, target_id: target_id)
                log.debug "[joint_attention] direct: from=#{from_agent} to=#{to_agent} target_id=#{target_id} result=#{result}"
                reply = { success: %i[directed already_attending].include?(result), result: result, target_id: target_id,
                  from_agent: from_agent, to_agent: to_agent }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[joint_attention] action=#{__method__} reason=#{result}") unless reply[:success]
                log.info("[joint_attention] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def establish_mutual_awareness(target_id:, agent_a:, agent_b:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = joint_focus_manager.establish_shared(target_id: target_id, agent_a: agent_a, agent_b: agent_b)
                log.debug "[joint_attention] mutual_awareness: target_id=#{target_id} " \
                          "agent_a=#{agent_a} agent_b=#{agent_b} result=#{result}"
                reply = { success: result == :established, result: result, target_id: target_id, agent_a: agent_a, agent_b: agent_b }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[joint_attention] action=#{__method__} reason=#{result}") unless reply[:success]
                log.info("[joint_attention] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_gaze(target_id:, agent_id:, gaze:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = joint_focus_manager.update_gaze(target_id: target_id, agent_id: agent_id, gaze: gaze)
                log.debug "[joint_attention] update_gaze: target_id=#{target_id} agent_id=#{agent_id} gaze=#{gaze} result=#{result}"
                reply = { success: result == :updated, result: result, target_id: target_id, agent_id: agent_id, gaze: gaze }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[joint_attention] action=#{__method__} reason=#{result}") unless reply[:success]
                log.info("[joint_attention] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def shared_focus(agent_a:, agent_b:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                targets = joint_focus_manager.shared_targets(agent_a: agent_a, agent_b: agent_b)
                log.debug "[joint_attention] shared_focus: agent_a=#{agent_a} agent_b=#{agent_b} count=#{targets.size}"
                reply = { success: true, agent_a: agent_a, agent_b: agent_b, shared_targets: targets.map(&:to_h), count: targets.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[joint_attention] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def attention_targets_for(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                targets = joint_focus_manager.targets_for_agent(agent_id: agent_id)
                log.debug "[joint_attention] targets_for: agent_id=#{agent_id} count=#{targets.size}"
                reply = { success: true, agent_id: agent_id, targets: targets.map(&:to_h), count: targets.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[joint_attention] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_joint_attention(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                joint_focus_manager.decay_all
                stats = joint_focus_manager.to_h
                log.debug "[joint_attention] decay_tick: targets=#{stats[:target_count]} agents=#{stats[:agent_count]}"
                reply = { success: true, targets: stats[:target_count], agents: stats[:agent_count], history: stats[:history_size] }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[joint_attention] action=#{__method__} targets=#{reply[:targets]} agents=#{reply[:agents]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def joint_attention_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                stats = joint_focus_manager.to_h
                log.debug "[joint_attention] stats: targets=#{stats[:target_count]} agents=#{stats[:agent_count]}"
                reply = { success: true, stats: stats }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[joint_attention] action=#{__method__} targets=#{stats[:target_count]} agents=#{stats[:agent_count]} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def joint_focus_manager
                @joint_focus_manager ||= Legion::Extensions::Agentic::Social::JointAttention::Helpers::JointFocusManager.new
              end
            end
          end
        end
      end
    end
  end
end
