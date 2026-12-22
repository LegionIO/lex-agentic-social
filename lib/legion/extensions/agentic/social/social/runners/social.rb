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

                {
                  groups:             social_graph.group_count,
                  agents_tracked:     social_graph.agents_tracked,
                  standing:           social_graph.social_standing,
                  ledger_size:        social_graph.reciprocity_ledger.size,
                  reputation_updates: build_reputation_updates,
                  task_evidence:      summary
                }.compact
              end

              def join_group(group_id:, role: :contributor, members: [], **)
                group = social_graph.join_group(group_id: group_id, role: role, members: members)
                log.info "[social] joined group=#{group_id} role=#{role}"
                { success: true, group_id: group_id, role: role, group: group }
              end

              def leave_group(group_id:, **)
                social_graph.leave_group(group_id)
                log.info "[social] left group=#{group_id}"
                { success: true, group_id: group_id }
              end

              def update_reputation(agent_id:, dimension:, signal:, **)
                result = social_graph.update_reputation(agent_id: agent_id, dimension: dimension.to_sym, signal: signal)
                return { success: false, error: 'invalid dimension' } unless result

                rep = social_graph.reputation_for(agent_id)
                log.debug "[social] reputation updated agent=#{agent_id} dim=#{dimension}"
                { success: true, reputation: rep }
              end

              def agent_reputation(agent_id:, **)
                rep = social_graph.reputation_for(agent_id)
                return { error: 'unknown agent' } unless rep

                log.debug "[social] reputation for #{agent_id}: #{rep[:composite]}"
                rep
              end

              def reciprocity_status(agent_id:, **)
                balance = social_graph.reciprocity_balance(agent_id)
                log.debug "[social] reciprocity #{agent_id}: #{balance}"
                balance
              end

              def record_exchange(agent_id:, action:, direction:, **)
                social_graph.record_reciprocity(agent_id: agent_id, action: action, direction: direction.to_sym)
                log.debug "[social] exchange agent=#{agent_id} dir=#{direction}"
                { success: true }
              end

              def report_violation(group_id:, type:, agent_id:, **)
                violation = social_graph.record_violation(group_id: group_id, type: type.to_sym, agent_id: agent_id)
                return { success: false, error: 'invalid group or violation type' } unless violation

                log.warn "[social] violation: #{type} by #{agent_id} in #{group_id}"
                { success: true, violation: violation, cohesion: social_graph.group_cohesion(group_id)&.round(4) }
              end

              def group_status(group_id:, **)
                return { error: 'unknown group' } unless social_graph.groups.key?(group_id)

                group = social_graph.groups[group_id]
                {
                  group_id:       group_id,
                  role:           group[:role],
                  members:        group[:members].size,
                  cohesion:       group[:cohesion].round(4),
                  cohesion_level: social_graph.classify_cohesion(group_id),
                  violations:     group[:violations].size
                }
              end

              def social_status(**)
                state = social_graph.to_h
                log.debug "[social] status: #{state[:social_standing]}"
                state
              end

              def social_stats(**)
                log.debug '[social] stats'

                {
                  groups:         social_graph.group_count,
                  agents_tracked: social_graph.agents_tracked,
                  standing:       social_graph.social_standing,
                  ledger_size:    social_graph.reciprocity_ledger.size,
                  group_roles:    social_graph.groups.transform_values { |g| g[:role] }
                }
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
