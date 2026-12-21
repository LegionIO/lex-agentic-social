# frozen_string_literal: true

require 'time'
require 'timeout'
require 'sequel'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/snapshot_subject'
require 'legion/extensions/agentic/social/social/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Social
        module Social
          module Helpers
            class SocialGraph
              include Legion::Logging::Helper

              attr_reader :groups, :reputation_scores, :reciprocity_ledger, :reputation_changes

              def initialize
                @groups = {}
                @reputation_scores = {}
                @reciprocity_ledger = []
                @reputation_changes = []
                @dirty = false
              end

              def dirty?
                @dirty
              end

              def mark_clean!
                @dirty = false
                self
              end

              def clear_reputation_changes!
                @reputation_changes = []
              end

              def to_apollo_entries(**)
                @reputation_scores.filter_map do |agent_id, scores|
                  attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                    identity: agent_id, prefix: %w[social_graph reputation]
                  )
                  next unless attributes

                  content = Legion::JSON.dump({
                                                agent_id:   agent_id.to_s,
                                                scores:     scores,
                                                updated_at: Time.now.utc.iso8601
                                              })
                  attributes.merge(content: content)
                end
              end

              def from_apollo(store:, **)
                result = store.query(text: 'social_graph reputation', tags: %w[social_graph reputation])
                return false unless result[:success] && result[:results]&.any?

                restored = false
                result[:results].each { |entry| restored = true if restore_from_entry(entry: entry) }
                restored
              rescue IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                error = IOError.new('Unable to restore reputation')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_reputation, source_class: e.class.name)
                false
              end

              def join_group(group_id:, role: :contributor, members: [])
                @groups[group_id] ||= {
                  role:       role,
                  members:    members.dup,
                  joined_at:  Time.now.utc,
                  norms:      [],
                  cohesion:   0.5,
                  violations: []
                }
                trim_groups
                @dirty = true
                @groups[group_id]
              end

              def leave_group(group_id)
                @groups.delete(group_id)
              end

              def update_role(group_id:, role:)
                return nil unless @groups.key?(group_id)
                return nil unless Legion::Extensions::Agentic::Social::Social::Helpers::Constants::ROLES.include?(role)

                @groups[group_id][:role] = role
              end

              def update_reputation(agent_id:, dimension:, signal:)
                return nil unless Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_DIMENSIONS.key?(dimension)

                @reputation_scores[agent_id] ||= Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_DIMENSIONS.keys.to_h { |d| [d, 0.5] }
                current = @reputation_scores[agent_id][dimension]
                new_score = ema(current, signal.clamp(0.0, 1.0), Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_ALPHA)
                @reputation_scores[agent_id][dimension] = new_score
                @reputation_changes << { agent_id: agent_id, dimension: dimension, score: new_score }
                @dirty = true
                new_score
              end

              def reputation_for(agent_id)
                scores = @reputation_scores[agent_id]
                return nil unless scores

                composite = 0.0
                Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_DIMENSIONS.each do |dim, config|
                  composite += scores[dim] * config[:weight]
                end

                {
                  agent_id:  agent_id,
                  scores:    scores.transform_values { |v| v.round(4) },
                  composite: composite.round(4),
                  standing:  classify_standing(composite)
                }
              end

              def social_standing
                return :neutral if @reputation_scores.empty?

                all_composites = @reputation_scores.map { |id, _| reputation_for(id)[:composite] }
                avg = all_composites.sum / all_composites.size.to_f
                classify_standing(avg)
              end

              def record_reciprocity(agent_id:, action:, direction:)
                @reciprocity_ledger << {
                  agent_id:  agent_id,
                  action:    action,
                  direction: direction,
                  at:        Time.now.utc
                }
                @reciprocity_ledger.shift while @reciprocity_ledger.size > Legion::Extensions::Agentic::Social::Social::Helpers::Constants::RECIPROCITY_WINDOW
                @dirty = true
              end

              def reciprocity_balance(agent_id)
                entries = @reciprocity_ledger.select { |e| e[:agent_id] == agent_id }
                given = entries.count { |e| e[:direction] == :given }
                received = entries.count { |e| e[:direction] == :received }

                { given: given, received: received, balance: given - received }
              end

              def record_violation(group_id:, type:, agent_id:)
                return nil unless @groups.key?(group_id)
                return nil unless Legion::Extensions::Agentic::Social::Social::Helpers::Constants::NORM_VIOLATIONS.include?(type)

                violation = { type: type, agent_id: agent_id, at: Time.now.utc }
                @groups[group_id][:violations] << violation
                reduce_cohesion(group_id, 0.1)
                violation
              end

              def group_cohesion(group_id)
                return nil unless @groups.key?(group_id)

                @groups[group_id][:cohesion]
              end

              def update_cohesion(group_id:, signal:)
                return nil unless @groups.key?(group_id)

                current = @groups[group_id][:cohesion]
                @groups[group_id][:cohesion] = ema(current, signal.clamp(0.0, 1.0), Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_ALPHA)
              end

              def classify_cohesion(group_id)
                cohesion = group_cohesion(group_id)
                return nil unless cohesion

                Legion::Extensions::Agentic::Social::Social::Helpers::Constants::COHESION_LEVELS.each do |level, threshold|
                  return level if cohesion >= threshold
                end
                :fractured
              end

              def group_count
                @groups.size
              end

              def agents_tracked
                @reputation_scores.keys.size
              end

              def to_h
                {
                  groups:          @groups.keys,
                  group_count:     @groups.size,
                  agents_tracked:  agents_tracked,
                  social_standing: social_standing,
                  ledger_size:     @reciprocity_ledger.size
                }
              end

              private

              def ema(current, observed, alpha)
                (current * (1.0 - alpha)) + (observed * alpha)
              end

              def classify_standing(composite)
                Legion::Extensions::Agentic::Social::Social::Helpers::Constants::STANDING_LEVELS.each do |level, threshold|
                  return level if composite >= threshold
                end
                :ostracized
              end

              def reduce_cohesion(group_id, amount)
                current = @groups[group_id][:cohesion]
                @groups[group_id][:cohesion] = [current - amount, 0.0].max
              end

              def trim_groups
                oldest = @groups.keys.sort_by { |k| @groups[k][:joined_at] }
                oldest.first([@groups.size - Legion::Extensions::Agentic::Social::Social::Helpers::Constants::MAX_GROUPS, 0].max).each { |k| @groups.delete(k) }
              end

              def valid_scores?(scores:)
                return false if scores.empty?

                scores.values.all? { |val| val.is_a?(Numeric) && val.real? && val.finite? && val.between?(0, 1) }
              end

              def restore_from_entry(entry:)
                return unless entry.is_a?(Hash) && entry[:content].is_a?(String)

                data = Legion::JSON.load(entry[:content])
                return unless data.is_a?(Hash) && data[:agent_id].is_a?(String) && !data[:agent_id].strip.empty?
                return unless data[:scores].is_a?(Hash)

                dimensions = Legion::Extensions::Agentic::Social::Social::Helpers::Constants::REPUTATION_DIMENSIONS
                scores = data[:scores].slice(*dimensions.keys)
                return unless valid_scores?(scores: scores)

                @reputation_scores[data[:agent_id]] ||= dimensions.keys.to_h { |dimension| [dimension, 0.5] }
                @reputation_scores[data[:agent_id]].merge!(scores.transform_values(&:to_f))
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Invalid reputation snapshot')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :decode_reputation)
                nil
              end
            end
          end
        end
      end
    end
  end
end
