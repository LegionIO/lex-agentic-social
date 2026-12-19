# frozen_string_literal: true

require 'legion/logging'
require 'legion/json'
require 'legion/data/helper'
require 'legion/data/local'
require 'legion/extensions/agentic/social/helpers/policy'
require 'legion/extensions/agentic/social/consent/helpers/tiers'

module Legion
  module Extensions
    module Agentic
      module Social
        module Consent
          module Helpers
            class ConsentMap
              include Legion::Logging::Helper
              include Legion::Data::Helper

              attr_reader :domains

              def initialize(**)
                @domains = {}
                load_from_local
              end

              def tier(domain:, **)
                entry = @domains[domain]
                return Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::DEFAULT_TIER unless entry

                entry[:tier]
              end

              def change_tier(domain:, tier:, **)
                return unless Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.valid_tier?(tier: tier)

                limit = Legion::Extensions::Agentic::Social::Helpers::Policy.consent[:history_limit]
                ensure_domain(domain)
                entry = @domains[domain]
                old_tier = entry[:tier]
                if old_tier != tier
                  entry[:pending_tier] = nil
                  entry[:pending_since] = nil
                  entry[:pending_timeout] = nil
                  entry[:pending_requested_by] = nil
                end
                entry[:tier] = tier
                entry[:last_changed_at] = Time.now.utc
                entry[:history] << { from: old_tier, to: tier, at: Time.now.utc }
                entry[:history].shift while entry[:history].size > limit
                persist!
              end

              def record_outcome(domain:, success:, **)
                ensure_domain(domain)
                entry = @domains[domain]
                entry[:total_actions] += 1
                if success
                  entry[:success_count] += 1
                else
                  entry[:failure_count] += 1
                end
                persist!
              end

              def success_rate(domain:, **)
                entry = @domains[domain]
                return 0.0 unless entry && entry[:total_actions].positive?

                entry[:success_count].to_f / entry[:total_actions]
              end

              def eligible_for_change?(domain:, **)
                eligible?(domain: domain, policy: Legion::Extensions::Agentic::Social::Helpers::Policy.consent)
              end

              def evaluate_promotion(domain:, **)
                policy = Legion::Extensions::Agentic::Social::Helpers::Policy.consent
                return :ineligible unless eligible?(domain: domain, policy: policy)

                rate = success_rate(domain: domain)
                current = tier(domain: domain)

                if rate >= policy[:promotion_threshold]
                  promoted = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.promote(current_tier: current)
                  return :already_max if promoted == current

                  :promote
                elsif rate < policy[:demotion_threshold]
                  demoted = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.demote(current_tier: current)
                  return :already_min if demoted == current

                  :demote
                else
                  :maintain
                end
              end

              def domain_count
                @domains.size
              end

              def to_h
                @domains.transform_values do |v|
                  { tier: v[:tier], success_rate: success_rate_from(v), total_actions: v[:total_actions],
                    pending_tier: v[:pending_tier], pending_since: v[:pending_since] }
                end
              end

              def request_approval(domain:, proposed_tier:, requested_by: 'system', **)
                timeout = Legion::Extensions::Agentic::Social::Helpers::Policy.consent[:approval_timeout_seconds]
                ensure_domain(domain)
                entry = @domains[domain]
                entry[:pending_tier] = proposed_tier
                entry[:pending_since] = Time.now
                entry[:pending_timeout] = timeout
                entry[:pending_requested_by] = requested_by
                persist!
                entry
              end

              def clear_pending!(domain:, **)
                entry = @domains[domain]
                return unless entry

                entry[:pending_tier] = nil
                entry[:pending_since] = nil
                entry[:pending_timeout] = nil
                entry[:pending_requested_by] = nil
                persist!
                entry
              end

              def pending?(domain:, **)
                entry = @domains[domain]
                return false unless entry

                !entry[:pending_tier].nil?
              end

              def pending_expired?(domain:, timeout: nil, **)
                entry = @domains[domain]
                return false unless entry && entry[:pending_since]

                # A sweep can shorten the window, never extend an earlier grant request.
                lifetime = entry[:pending_timeout]
                return true unless lifetime

                Time.now - entry[:pending_since] > [lifetime, timeout].compact.min
              end

              def save_to_local(**)
                return unless local_data_connected?

                dataset = local_data_connection[:consent_domains]
                @domains.each do |domain_key, entry|
                  row = {
                    domain_key:      domain_key,
                    tier:            entry[:tier].to_s,
                    success_count:   entry[:success_count],
                    failure_count:   entry[:failure_count],
                    total_actions:   entry[:total_actions],
                    last_changed_at: entry[:last_changed_at],
                    history:         Legion::JSON.dump(entry[:history].map { |h| h.transform_values(&:to_s) })
                  }
                  existing = dataset.where(domain_key: domain_key).first
                  if existing
                    dataset.where(domain_key: domain_key).update(row.except(:domain_key))
                  else
                    dataset.insert(row)
                  end
                end
              rescue Sequel::Error => e
                error = Sequel::Error.new('Unable to save consent')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :save_consent, source_class: e.class.name)
                false
              end

              def load_from_local(**)
                return unless local_data_connected?

                local_data_connection[:consent_domains].each do |row|
                  key = row[:domain_key]
                  history = restore_history(row[:history])

                  @domains[key] = new_entry
                  @domains[key].merge!(
                    tier:            row[:tier].to_sym,
                    success_count:   row[:success_count].to_i,
                    failure_count:   row[:failure_count].to_i,
                    total_actions:   row[:total_actions].to_i,
                    last_changed_at: row[:last_changed_at],
                    history:         history
                  )
                end
              rescue Sequel::Error => e
                error = Sequel::Error.new('Unable to load consent')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :load_consent, source_class: e.class.name)
                false
              end

              private

              def eligible?(domain:, policy:, **)
                entry = @domains[domain]
                return false unless entry && entry[:total_actions] >= policy[:min_actions]

                !entry[:last_changed_at] || (Time.now.utc - entry[:last_changed_at]) >= policy[:cooldown_seconds]
              end

              def restore_history(raw)
                return [] if raw.nil?

                rows = Legion::JSON.load(raw)
                return [] unless rows.is_a?(Array)

                # Existing history is decoded at its original capacity, independent of policy.
                rows.last(Legion::Extensions::Agentic::Social::CONSENT_HISTORY_CAPACITY).filter_map do |row|
                  next unless row.is_a?(Hash)

                  from = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::TIERS.find { |tier| tier.to_s == row[:from] }
                  to = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::TIERS.find { |tier| tier.to_s == row[:to] }
                  { from: from, to: to, at: row[:at] } if from && to
                end
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Invalid consent history')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :decode_consent_history)
                []
              end

              def ensure_domain(domain)
                @domains[domain] = new_entry unless @domains.key?(domain)
              end

              def new_entry
                {
                  tier:                 Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::DEFAULT_TIER,
                  success_count:        0,
                  failure_count:        0,
                  total_actions:        0,
                  last_changed_at:      nil,
                  history:              [],
                  pending_tier:         nil,
                  pending_since:        nil,
                  pending_timeout:      nil,
                  pending_requested_by: nil
                }
              end

              def persist!
                save_to_local
              end

              def success_rate_from(entry)
                return 0.0 if entry[:total_actions].zero?

                entry[:success_count].to_f / entry[:total_actions]
              end
            end
          end
        end
      end
    end
  end
end
