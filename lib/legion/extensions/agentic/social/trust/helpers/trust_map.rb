# frozen_string_literal: true

require 'time'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/snapshot_subject'
require 'legion/extensions/agentic/social/trust/helpers/trust_model'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          module Helpers
            class TrustMap
              include Legion::Logging::Helper

              attr_reader :entries

              def initialize(**)
                @entries = {}
                @dirty = false
              end

              def dirty?
                @dirty
              end

              def mark_clean!
                @dirty = false
                self
              end

              def entry(agent_id:, domain: :general, partner_identity: nil, **)
                @entries[key(agent_id, domain, partner_identity)]
              end

              def ensure_entry(agent_id:, domain: :general, partner_identity: nil, **)
                index = key(agent_id, domain, partner_identity)
                @entries[index] ||= Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.new_trust_entry(
                  agent_id: agent_id, domain: domain
                ).tap { |record| record[:partner_identity] = index.first if index.first }
              end

              def record_interaction(agent_id:, positive:, domain: :general, partner_identity: nil, **)
                log.debug("[trust] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                entry = ensure_entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                entry[:interaction_count] += 1
                entry[:last_interaction] = Time.now.utc

                dimensions = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS
                if positive
                  entry[:positive_count] += 1
                  reward = policy[:reinforcement]
                  dimensions.each do |dim|
                    entry[:dimensions][dim] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.clamp(value: entry[:dimensions][dim] + reward)
                  end
                else
                  entry[:negative_count] += 1
                  penalty = policy[:penalty]
                  dimensions.each do |dim|
                    entry[:dimensions][dim] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.clamp(value: entry[:dimensions][dim] - penalty)
                  end
                end

                entry[:composite] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.composite_score(dimensions: entry[:dimensions])
                @dirty = true
                entry
              end

              def erase_partner!(identity:, **)
                log.debug("[trust] action=#{__method__} phase=start")
                return 0 if identity.to_s.strip.empty?

                removed = @entries.keys.select { |owner, _agent, _domain| owner == identity.to_s }
                removed.each { |k| @entries.delete(k) }
                @dirty = true if removed.any?
                removed.size
              end

              def reinforce_dimension(agent_id:, dimension:, domain: :general, partner_identity: nil,
                                      amount: nil, **)
                log.debug("[trust] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                amount = policy[:reinforcement] if amount.nil?
                entry = ensure_entry(agent_id: agent_id, domain: domain, partner_identity: partner_identity)
                return unless Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.include?(dimension)

                current = entry[:dimensions][dimension]
                entry[:dimensions][dimension] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.clamp(value: current + amount)
                entry[:composite] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.composite_score(dimensions: entry[:dimensions])
                @dirty = true
              end

              def decay_all(**)
                log.debug("[trust] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                rate = policy[:decay_rate]
                decayed = 0
                @entries.each_value do |entry|
                  Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.each do |dim|
                    old = entry[:dimensions][dim]
                    entry[:dimensions][dim] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.clamp(value: old - rate)
                  end
                  entry[:composite] = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel.composite_score(dimensions: entry[:dimensions])
                  decayed += 1
                end
                @dirty = true if decayed.positive?
                decayed
              end

              def trusted_agents(domain: :general, partner_identity: nil,
                                 min_trust: nil, **)
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                min_trust = policy[:consider_threshold] if min_trust.nil?
                selected = @entries.filter_map do |(owner, _agent, _domain), entry|
                  next unless owner == partner_identity&.to_s

                  entry if entry[:domain] == domain && entry[:composite] >= min_trust
                end
                selected.sort_by { |entry| -entry[:composite] }
              end

              def delegatable_agents(domain: :general, partner_identity: nil, **)
                policy = Legion::Extensions::Agentic::Social.settings[:trust]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.trust!(policy: policy)
                threshold = policy[:delegate_threshold]
                trusted_agents(domain: domain, min_trust: threshold, partner_identity: partner_identity)
              end

              def count
                @entries.size
              end

              # The default view is deployment-wide. A caller must explicitly
              # request one partner before private rows can cross this boundary.
              def to_apollo_entries(partner_identity: nil, **)
                tags = trust_tags(partner_identity: partner_identity)
                return [] unless tags

                @entries.filter_map do |(owner, _agent, _domain), entry|
                  next unless owner == partner_identity&.to_s

                  attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                    identity: entry[:agent_id], prefix: tags, suffix: [entry[:domain].to_s], private_data: !owner.nil?
                  )
                  next unless attributes

                  content = Legion::JSON.dump({
                                                agent_id:          entry[:agent_id].to_s,
                                                trust_scope:       owner && tags.last,
                                                domain:            entry[:domain].to_s,
                                                dimensions:        entry[:dimensions],
                                                composite:         entry[:composite],
                                                interaction_count: entry[:interaction_count],
                                                positive_count:    entry[:positive_count],
                                                negative_count:    entry[:negative_count],
                                                last_interaction:  entry[:last_interaction]&.iso8601,
                                                created_at:        entry[:created_at]&.iso8601
                                              })
                  attributes.merge(content: content)
                end
              end

              def from_apollo(store:, partner_identity: nil, **)
                log.debug("[trust] action=#{__method__} phase=start")
                tags = trust_tags(partner_identity: partner_identity)
                return false unless tags

                result = store.query(text: 'trust trust_entry', tags: tags)
                return false unless result[:success] && result[:results]&.any?

                # Restore every peer and domain even after the first accepted row.
                restored = false
                owner = partner_identity&.to_s
                result[:results].each { |entry| restored = true if restore_from_entry(entry: entry, owner: owner, tags: tags) }
                restored
              rescue IOError, SystemCallError => e
                error = IOError.new('Trust snapshot unavailable')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_trust, source_class: e.class.name)
                false
              end

              def key(agent_id, domain, partner_identity = nil)
                owner = partner_identity.to_s.dup.freeze unless partner_identity.nil?
                [owner, agent_id.to_s.dup.freeze, domain.to_s.dup.freeze].freeze
              end

              def trust_tags(partner_identity:)
                prefix = %w[trust trust_entry]
                return prefix if partner_identity.nil?
                return if partner_identity.to_s.strip.empty?

                # Classify the owner as well as the peer. A blocked or unknown
                # subject cannot be serialized or restored through this view.
                attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                  identity: partner_identity, prefix: prefix, private_data: true
                )
                return unless attributes

                subject = attributes[:tags].find { |tag| tag.start_with?('subject:') }
                prefix + [subject.sub(/\Asubject:/, 'owner:')] if subject
              end

              def scoped_entry?(entry:, data:, tags:)
                return false unless entry[:source_channel] == 'gaia' && entry[:access_scope] == 'private'
                return false unless data[:trust_scope] == tags.last

                expected = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                  identity: data[:agent_id], prefix: tags, suffix: [data[:domain].to_s], private_data: true
                )
                actual = entry[:tags].is_a?(String) ? Legion::JSON.load(entry[:tags]) : entry[:tags]
                expected && actual.is_a?(Array) && actual.all?(String) && actual.sort == expected[:tags].sort
              end

              def deployment_entry?(entry)
                return false if entry[:source_channel].to_s.strip.casecmp?('gaia') || entry[:access_scope].to_s.strip.casecmp?('private')

                tags = entry[:tags].is_a?(String) ? Legion::JSON.load(entry[:tags]) : entry[:tags]
                return false unless tags.is_a?(Array) && (%w[trust trust_entry] - tags).empty?

                tags.none? do |tag|
                  name = tag.to_s.strip.downcase
                  name == 'partner' || name.start_with?('partner:', 'owner:', 'i:', 'a:', 'cal:', 'subject:')
                end
              end

              def valid_snapshot?(data:)
                return false unless data.is_a?(Hash) && data.values_at(:partner_identity, :identity, :identity_key, :agent_tag).compact.empty?
                return false unless data[:agent_id].is_a?(String) && !data[:agent_id].strip.empty?

                domain = data.fetch(:domain, 'general')
                dimensions = data.fetch(:dimensions, {})
                return false unless domain.is_a?(String) && !domain.empty? && dimensions.is_a?(Hash)

                valid_trust_values?(dimensions: dimensions, data: data)
              end

              def restore_from_entry(entry:, owner:, tags:)
                return unless entry.is_a?(Hash) && entry[:content].is_a?(String)
                return unless owner || deployment_entry?(entry)

                data = Legion::JSON.load(entry[:content])
                return unless valid_snapshot?(data: data)
                return if owner.nil? && data[:trust_scope]
                return if owner && !scoped_entry?(entry: entry, data: data, tags: tags)

                agent_id = data[:agent_id]
                domain = data.fetch(:domain, 'general')
                dimensions = data.fetch(:dimensions, {})
                neutral = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
                restored = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.to_h do |dimension|
                  [dimension, dimensions.fetch(dimension, neutral).to_f]
                end
                @entries[key(agent_id, domain, owner)] = {
                  agent_id:          agent_id,
                  partner_identity:  owner,
                  domain:            domain.to_sym,
                  dimensions:        restored,
                  composite:         data.fetch(:composite, neutral).to_f,
                  interaction_count: data.fetch(:interaction_count, 0),
                  positive_count:    data.fetch(:positive_count, 0),
                  negative_count:    data.fetch(:negative_count, 0),
                  last_interaction:  parse_time(data[:last_interaction]),
                  created_at:        parse_time(data[:created_at]) || Time.now.utc
                }
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Malformed trust snapshot')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_trust_entry)
                nil
              end

              def valid_trust_values?(dimensions:, data:)
                scores = dimensions.values
                scores << data[:composite] if data.key?(:composite)
                return false unless scores.all? { |value| value.is_a?(Numeric) && value.finite? && value.between?(0, 1) }

                counts = data.slice(:interaction_count, :positive_count, :negative_count)
                counts.values.all? { |value| value.is_a?(Integer) && !value.negative? }
              end

              def parse_time(value)
                return nil if value.nil?
                return value if value.is_a?(Time)

                Time.parse(value.to_s)
              rescue ArgumentError => e
                error = e.class.new('Malformed trust timestamp')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_trust_timestamp)
                nil
              end
            end
          end
        end
      end
    end
  end
end
