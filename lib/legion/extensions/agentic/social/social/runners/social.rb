# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/social/helpers/social_graph'
require 'legion/extensions/agentic/social/task_evidence'

module Legion
  module Extensions
    module Agentic
      module Social
        module Social
          module Runners
            module Social
              extend self
              include Legion::Logging::Helper

              def update_social(tick_results: {}, human_observations: [], identity: nil, agent_id: nil, task_evidence: nil, **scope)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                count = human_observations.is_a?(Array) ? human_observations.size : :invalid
                log.debug("[social] action=#{__method__} observations=#{count} evidence=#{!task_evidence.nil?}")
                policy = Legion::Extensions::Agentic::Social.settings[:social_graph]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.social_graph!(policy: policy)
                social_graph.clear_reputation_changes!
                extract_social_signals(tick_results, policy: policy)
                # Contact is recorded once by the host. Only a scoped value
                # carries observed decisions, never an arbitrary posted Hash.
                if task_evidence.is_a?(Legion::Extensions::Agentic::Social::TaskEvidence) && matching_contacts?(observations: human_observations,
                                                                                                                identity: identity, scope: scope)
                  summary = task_evidence.summary(identity: identity, agent_id: agent_id, context_key: scope[:context_key],
                                                  generation: scope[:generation], event_id: scope[:event_id])
                end

                log.debug "[social] groups=#{social_graph.group_count} " \
                          "agents=#{social_graph.agents_tracked} standing=#{social_graph.social_standing}"

                reply = {
                  groups:             social_graph.group_count,
                  agents_tracked:     social_graph.agents_tracked,
                  standing:           social_graph.social_standing,
                  ledger_size:        social_graph.reciprocity_ledger.size,
                  reputation_updates: build_reputation_updates,
                  task_evidence:      summary
                }.compact
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} groups=#{reply[:groups]} agents=#{reply[:agents_tracked]} evidence=#{!summary.nil?} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def join_group(group_id:, role: :contributor, members: [], **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[social] action=#{__method__} members=#{members.is_a?(Array) ? members.size : :invalid}")
                group = social_graph.join_group(group_id: group_id, role: role, members: members)
                log.info "[social] joined group=#{group_id} role=#{role}"
                reply = { success: true, group_id: group_id, role: role, group: group }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} joined=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def leave_group(group_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[social] action=#{__method__} operation=leave")
                removed = social_graph.leave_group(group_id)
                left = !removed.nil?
                log.info "[social] left group=#{group_id}"
                reply = { success: true, group_id: group_id, left: left }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} left=#{left} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_reputation(agent_id:, dimension:, signal:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = social_graph.update_reputation(agent_id: agent_id, dimension: dimension.to_sym, signal: signal)
                unless result
                  log.warn("[social] action=#{__method__} reason=invalid_dimension")
                  return { success: false, error: 'invalid dimension' }
                end

                rep = social_graph.reputation_for(agent_id)
                log.debug "[social] reputation updated agent=#{agent_id} dim=#{dimension}"
                reply = { success: true, reputation: rep }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} updated=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def agent_reputation(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                rep = social_graph.reputation_for(agent_id)
                unless rep
                  log.warn("[social] action=#{__method__} reason=unknown_agent")
                  return { error: 'unknown agent' }
                end

                log.debug "[social] reputation for #{agent_id}: #{rep[:composite]}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} found=true duration_ms=#{elapsed_ms.round(3)}")
                rep
              end

              def reciprocity_status(agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                balance = social_graph.reciprocity_balance(agent_id)
                log.debug "[social] reciprocity #{agent_id}: #{balance}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} result=reported duration_ms=#{elapsed_ms.round(3)}")
                balance
              end

              def record_exchange(agent_id:, action:, direction:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                social_graph.record_reciprocity(agent_id: agent_id, action: action, direction: direction.to_sym)
                log.debug "[social] exchange agent=#{agent_id} dir=#{direction}"
                reply = { success: true }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} recorded=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def report_violation(group_id:, type:, agent_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[social] action=#{__method__} check=group_and_type")
                violation = social_graph.record_violation(group_id: group_id, type: type.to_sym, agent_id: agent_id)
                unless violation
                  log.warn("[social] action=#{__method__} reason=invalid_group_or_violation_type")
                  return { success: false, error: 'invalid group or violation type' }
                end

                log.warn "[social] violation: #{type} by #{agent_id} in #{group_id}"
                reply = { success: true, violation: violation, cohesion: social_graph.group_cohesion(group_id)&.round(4) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} recorded=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def group_status(group_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[social] action=#{__method__} phase=start")
                unless social_graph.groups.key?(group_id)
                  log.warn("[social] action=#{__method__} reason=unknown_group")
                  return { error: 'unknown group' }
                end

                group = social_graph.groups[group_id]
                reply = {
                  group_id:       group_id,
                  role:           group[:role],
                  members:        group[:members].size,
                  cohesion:       group[:cohesion].round(4),
                  cohesion_level: social_graph.classify_cohesion(group_id),
                  violations:     group[:violations].size
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} members=#{reply[:members]} violations=#{reply[:violations]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def social_status(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                state = social_graph.to_h
                log.debug "[social] status: #{state[:social_standing]}"
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} result=reported duration_ms=#{elapsed_ms.round(3)}")
                state
              end

              def social_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[social] stats'

                reply = {
                  groups:         social_graph.group_count,
                  agents_tracked: social_graph.agents_tracked,
                  standing:       social_graph.social_standing,
                  ledger_size:    social_graph.reciprocity_ledger.size,
                  group_roles:    social_graph.groups.transform_values { |g| g[:role] }
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social] action=#{__method__} groups=#{reply[:groups]} agents=#{reply[:agents_tracked]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def social_graph
                @social_graph ||= Legion::Extensions::Agentic::Social::Social::Helpers::SocialGraph.new
              end

              def matching_contacts?(observations:, identity:, scope:)
                return false unless observations.is_a?(Array)

                observations.all? do |row|
                  row.is_a?(Hash) && row[:identity] == identity &&
                    row.values_at(:event_id, :context_key, :generation) == scope.values_at(:event_id, :context_key, :generation)
                end
              end

              def build_reputation_updates
                social_graph.reputation_changes
                            .group_by { |c| c[:agent_id] }
                            .map do |agent_id, changes|
                  rep = social_graph.reputation_for(agent_id)
                  {
                    agent_id:  agent_id,
                    changes:   changes,
                    composite: rep&.dig(:composite),
                    standing:  rep&.dig(:standing)
                  }
                end
              end

              def extract_social_signals(tick_results, policy:)
                extract_trust_signals(tick_results)
                extract_mesh_signals(tick_results, policy: policy)
              end

              def extract_trust_signals(tick_results)
                trust_updates = tick_results.dig(:trust, :updates)
                return unless trust_updates.is_a?(Array)

                trust_updates.each do |update|
                  signal = update[:score]
                  next unless signal.is_a?(Numeric) && signal.real? && signal.finite? && signal.between?(0, 1)

                  social_graph.update_reputation(
                    agent_id:  update[:agent_id],
                    dimension: :reliability,
                    signal:    signal
                  )
                end
              end

              def extract_mesh_signals(tick_results, policy:)
                peer_count = tick_results.dig(:mesh_interface, :peer_count) || 0
                return if peer_count.zero?

                social_graph.groups.each_key do |group_id|
                  social_graph.update_cohesion(group_id: group_id, signal: [peer_count * policy[:mesh_peer_weight], 1.0].min)
                end
              end
            end
          end
        end
      end
    end
  end
end
