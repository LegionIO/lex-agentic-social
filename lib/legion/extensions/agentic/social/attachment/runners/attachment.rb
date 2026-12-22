# frozen_string_literal: true

require 'time'
require 'timeout'
require 'sequel'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/snapshot_subject'
require 'legion/extensions/agentic/social/attachment/helpers/constants'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_model'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_store'
require 'legion/extensions/agentic/social/attachment/subject'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          module Runners
            module Attachment
              extend self
              include Legion::Logging::Helper

              def update_attachment(tick_results: {}, human_observations: [], identity: nil, agent_id: nil, subject: nil, snapshot: nil,
                                    event_id: nil, **contact)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[attachment] action=#{__method__} scoped=#{!subject.nil?} snapshot=#{!snapshot.nil?}")
                if subject || snapshot || event_id
                  unless matching_subject?(subject: subject, identity: identity, agent_id: agent_id)
                    log.warn("[attachment] action=#{__method__} reason=unverified_subject")
                    return { success: false, agents_updated: 0, reason: :unverified_subject }
                  end

                  result = subject.accept(snapshot: snapshot, event_id: event_id, channel_id: contact[:channel_id], direct_address: contact[:direct_address])
                  elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                  if result
                    log.info("[attachment] action=#{__method__} agents_updated=#{result[:agents_updated]} duration_ms=#{elapsed_ms.round(3)}")
                  else
                    log.warn("[attachment] action=#{__method__} reason=invalid_snapshot duration_ms=#{elapsed_ms.round(3)}")
                  end
                  return result || { success: false, agents_updated: 0, reason: :invalid_snapshot }
                end

                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                agents = collect_agent_ids(tick_results, human_observations)
                if agents.empty?
                  log.debug("[attachment] action=#{__method__} agents_updated=0")
                  return { agents_updated: 0 }
                end

                agents.each do |agent_id|
                  model = attachment_store.get_or_create(agent_id)
                  signals = extract_signals(agent_id, tick_results, human_observations)
                  model.update_from_signals(signals)
                  model.update_stage!
                  model.derive_style!(extract_style_signals(agent_id, human_observations))
                end

                reply = { agents_updated: agents.size, models: agents.map { |id| attachment_store.get(id)&.to_h } }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[attachment] action=#{__method__} agents_updated=#{agents.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reflect_on_bonds(identity: nil, agent_id: nil, subject: nil, snapshot: nil, pattern: nil, min_intervals: nil, now: Time.now.utc, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[attachment] action=#{__method__} scoped=#{!subject.nil?} pattern=#{!pattern.nil?}")
                if subject || snapshot || pattern
                  unless matching_subject?(subject: subject, identity: identity, agent_id: agent_id)
                    log.warn("[attachment] action=#{__method__} reason=unverified_subject")
                    return { success: false, status: :unavailable, reason: :unverified_subject }
                  end

                  model = subject.restore(snapshot: snapshot)
                  unless model
                    log.warn("[attachment] action=#{__method__} reason=unverified_snapshot")
                    return { success: false, status: :unavailable, reason: :unverified_snapshot }
                  end

                  bond = bond_reflection(model: model, patterns: {}, arc: {})
                  bond[:interaction_count] = model.interaction_count
                  bond[:absence_exceeds_pattern] = subject.gap_exceeded?(snapshot: snapshot, pattern: pattern, min_intervals: min_intervals, now: now)
                  elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                  log.info("[attachment] action=#{__method__} bonds_reflected=1 gap_exceeded=#{bond[:absence_exceeds_pattern]} " \
                           "duration_ms=#{elapsed_ms.round(3)}")
                  return { success: true, bonds_reflected: 1, partner_bond: bond }
                end

                result = stored_reflection(identity: identity, agent_id: agent_id)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                if result[:success] == false
                  log.warn("[attachment] action=#{__method__} reason=#{result[:reason] || result[:error]} duration_ms=#{elapsed_ms.round(3)}")
                else
                  log.info("[attachment] action=#{__method__} bonds_reflected=#{result[:bonds_reflected]} duration_ms=#{elapsed_ms.round(3)}")
                end
                result
              rescue Legion::JSON::ParseError, IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                failure = IOError.new('Bond reflection unavailable')
                frame = caller_locations(0, 1).first
                failure.set_backtrace(["#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'"])
                handle_exception(failure, level: :warn, operation: :reflect_on_bonds, source_class: e.class.name)
                { success: false, status: :unavailable, reason: :reflection_unavailable, error: :reflection_unavailable }
              end

              def attachment_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[attachment] action=#{__method__} source=attachment_store")
                partner_id    = resolve_partner_id
                partner_model = attachment_store.get(partner_id) if partner_id
                reply = {
                  bonds_tracked: attachment_store.all_models.size,
                  partner_bond:  partner_model&.to_h
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[attachment] action=#{__method__} bonds=#{reply[:bonds_tracked]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def matching_subject?(subject:, identity:, agent_id:)
                subject.is_a?(Legion::Extensions::Agentic::Social::Attachment::Subject) && subject.matches?(identity: identity, agent_id: agent_id)
              end

              def stored_reflection(identity:, agent_id:)
                store = apollo_local_store
                return { success: false, error: :no_store } unless store

                scope = reflection_scope(identity: identity, agent_id: agent_id)
                return { success: false, status: :unavailable, reason: :unverified_partner } unless scope

                model = attachment_store.get(scope[:identity])
                return { bonds_reflected: 0, partner_bond: nil } unless model

                patterns = bond_snapshot(store: store, scope: scope, kind: 'communication_pattern')
                arc = bond_snapshot(store: store, scope: scope, kind: 'relationship_arc')
                if scope[:agent_tag] && ((patterns.empty? && arc.empty?) || scope != reflection_scope(identity: identity, agent_id: agent_id))
                  return { success: false, status: :unavailable, reason: :unverified_snapshot }
                end

                { bonds_reflected: 1, partner_bond: bond_reflection(model: model, patterns: patterns, arc: arc) }
              end

              def attachment_store
                @attachment_store ||= Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentStore.new
              end

              def collect_agent_ids(tick_results, human_observations)
                ids = Set.new
                (tick_results.dig(:social_cognition, :reputation_updates) || []).each do |u|
                  ids << u[:agent_id].to_s if u[:agent_id]
                end
                human_observations.each { |o| ids << o[:agent_id].to_s if o[:agent_id] }
                ids.to_a
              end

              def extract_signals(agent_id, tick_results, human_observations)
                reputation = (tick_results.dig(:social_cognition, :reputation_updates) || [])
                             .find { |u| u[:agent_id].to_s == agent_id }
                prediction = tick_results.dig(:theory_of_mind, :prediction_accuracy) || {}
                obs = human_observations.select { |o| o[:agent_id].to_s == agent_id }

                saturation = Legion::Extensions::Agentic::Social.settings[:attachment][:frequency_saturation]
                direct_count = obs.count { |o| o[:direct_address] }
                channels = obs.filter_map { |o| o[:channel] }.uniq

                {
                  frequency_score:      obs.size.clamp(0, saturation).fdiv(saturation),
                  reciprocity_score:    (reputation&.dig(:composite) || 0.0).clamp(0.0, 1.0),
                  prediction_accuracy:  (prediction[agent_id] || 0.0).clamp(0.0, 1.0),
                  direct_address_ratio: obs.empty? ? 0.0 : (direct_count.to_f / obs.size).clamp(0.0, 1.0),
                  channel_consistency:  channels.size <= 1 ? 1.0 : (1.0 / channels.size).clamp(0.0, 1.0)
                }
              end

              def extract_style_signals(agent_id, human_observations)
                obs = human_observations.select { |o| o[:agent_id].to_s == agent_id }
                saturation = Legion::Extensions::Agentic::Social.settings[:attachment][:frequency_saturation]
                direct_count = obs.count { |o| o[:direct_address] }
                {
                  frequency_variance:    compute_frequency_variance(obs),
                  reciprocity_imbalance: compute_reciprocity_imbalance(obs),
                  frequency:             obs.size.clamp(0, saturation).fdiv(saturation),
                  direct_address_ratio:  obs.empty? ? 0.0 : direct_count.to_f / obs.size
                }
              end

              def compute_frequency_variance(observations)
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                return 0.0 if observations.size < policy[:variance_min_observations]

                timestamps = observations.filter_map { |o| o[:observed_at] || o[:timestamp] }
                return 0.0 if timestamps.size < policy[:variance_min_observations]

                buckets = timestamps.group_by { |t| t.to_i / policy[:variance_bucket_seconds] }
                counts  = buckets.values.map { |b| b.size.to_f }
                mean    = counts.sum / counts.size
                variance = counts.sum { |c| (c - mean)**2 } / counts.size
                [variance / [mean, 1.0].max, 1.0].min
              end

              def compute_reciprocity_imbalance(observations)
                return 0.0 if observations.empty?

                initiated = observations.count { |o| o[:initiated_by] == :agent || o[:direction] == :outgoing }
                received  = observations.size - initiated
                total     = observations.size.to_f
                return 0.0 if total.zero?

                ((initiated - received).abs / total).clamp(0.0, 1.0)
              end

              def resolve_partner_id
                if defined?(Legion::Gaia::BondRegistry)
                  bond = Legion::Gaia::BondRegistry.all_bonds.find { |b| b[:role] == :partner }
                  return bond&.dig(:identity)&.to_s
                end

                strongest = attachment_store.all_models.max_by(&:attachment_strength)
                strongest&.agent_id
              end

              def apollo_local_store
                # Apollo is optional. Loading only legion/apollo/local/reference
                # defines Local without loading the knowledge store.
                return unless defined?(Legion::Apollo::Local.started?) && Legion::Apollo::Local.started?
                return if defined?(Legion::Gaia) && !defined?(Legion::Apollo::Local.gaia_entries)

                Legion::Apollo::Local
              end

              def reflection_scope(identity:, agent_id:)
                # Only a standalone client may choose the strongest local model.
                hosted = defined?(Legion::Gaia)
                identity = resolve_partner_id if !hosted && identity.nil?
                return unless identity.is_a?(String) && identity.valid_encoding? && !identity.strip.empty?

                attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                  identity: identity, prefix: [], private_data: true
                )
                return unless attributes
                return { identity: identity, tags: attributes[:tags] } unless hosted
                return unless attributes[:tags].include?('partner')

                hosted_scope(identity: identity, agent_id: agent_id, tags: attributes[:tags])
              end

              def hosted_scope(identity:, agent_id:, tags:)
                # GAIA is optional. Remove this capability gate once 0.12.0
                # is the minimum host. Never fall back to a public query.
                return unless defined?(Legion::Gaia.agent_id) && defined?(Legion::Gaia::BondRegistry.blocked?)
                return unless defined?(Legion::Gaia::TrackerPersistence.entries_for)
                return unless defined?(Legion::Gaia::TrackerPersistence.identity_tag) && defined?(Legion::Gaia::TrackerPersistence.agent_tag)
                return if agent_id && agent_id.to_s != Legion::Gaia.agent_id.to_s

                agent = Legion::Gaia::TrackerPersistence.agent_tag
                owner = Legion::Gaia::TrackerPersistence.identity_tag(identity: identity)
                return unless agent && owner

                { identity: identity, tags: tags + [agent, owner], agent_tag: agent, identity_key: owner }
              end

              def bond_snapshot(store:, scope:, kind:)
                tags = ['bond', kind, *scope[:tags]]
                rows = if scope[:agent_tag]
                         Legion::Gaia::TrackerPersistence.entries_for(store: store, tags: tags)
                       else
                         result = store.query(text: kind, tags: tags)
                         result[:results] if result.is_a?(Hash) && result[:success] == true
                       end
                return {} unless rows.is_a?(Array)

                rows.each do |row|
                  next unless row.is_a?(Hash) && row[:content].is_a?(String)

                  data = Legion::JSON.load(row[:content])
                  next unless data.is_a?(Hash) && data[:agent_id] == scope[:identity]
                  next if scope[:agent_tag] && data[:identity] != scope[:identity]
                  next unless data[:agent_tag] == scope[:agent_tag] && data[:identity_key] == scope[:identity_key]

                  return data
                end
                {}
              end

              def bond_reflection(model:, patterns:, arc:)
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                health = compute_relationship_health(model: model, comm_patterns: patterns, arc_state: arc, weights: policy[:health_weights])
                {
                  stage:                   model.bond_stage,
                  strength:                model.attachment_strength,
                  style:                   model.attachment_style,
                  health:                  health,
                  milestones_today:        arc[:milestones_today] || [],
                  narrative:               build_narrative(model, health, arc),
                  absence_exceeds_pattern: absence_exceeds_pattern?(pattern: patterns, multiplier: policy[:absence_gap_multiplier])
                }
              end

              def compute_relationship_health(model:, comm_patterns:, arc_state:, weights:, **)
                return 0.0 unless model

                strength_component    = model.attachment_strength * weights[:strength]
                # Missing observations contribute the neutral midpoint.
                reciprocity_component = (arc_state[:reciprocity_balance] || 0.5) * weights[:reciprocity]
                consistency_component = (comm_patterns[:consistency] || 0.5) * weights[:consistency]
                (strength_component + reciprocity_component + consistency_component).clamp(0.0, 1.0)
              end

              def build_narrative(model, health, arc_state)
                return nil unless model

                stage     = model.bond_stage
                style     = model.attachment_style
                chapter   = arc_state[:current_chapter]
                parts     = ["Bond is #{stage} (#{style} style)"]
                parts << "health: #{format('%.1f', health)}" if health
                parts << "chapter: #{chapter}" if chapter
                milestones = arc_state[:milestones_today]
                parts << "#{milestones.size} milestone(s) today" if milestones&.any?
                "#{parts.join(', ')}."
              end

              # Use the same subject-checked observation as the health score.
              # A freshly constructed memory runner has no interaction history.
              def absence_exceeds_pattern?(pattern:, multiplier:, **)
                gap = pattern[:average_gap_seconds] || pattern[:avg_gap]
                return false unless gap.is_a?(Numeric) && gap.finite? && gap.positive?

                last = pattern[:last_interaction_at]
                return false unless last.is_a?(String) && last.ascii_only? && last.bytesize.between?(1, 64)

                observed_at = begin
                  Time.parse(last)
                rescue ArgumentError => e
                  raise IOError, 'Invalid interaction timestamp', e.backtrace, cause: nil
                end
                (Time.now - observed_at) > gap * multiplier
              end
            end
          end
        end
      end
    end
  end
end
