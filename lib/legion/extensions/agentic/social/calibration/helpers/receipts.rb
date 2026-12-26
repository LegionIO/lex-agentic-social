# frozen_string_literal: true

require 'legion/extensions/agentic/social/calibration/helpers/constants'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Helpers
            # In-memory, single-use receipts. The owner serializes access. GAIA owns
            # durable delivery and deduplication across processes.
            class Receipts
              SOURCE_IDS = %i[adjustment_ids behavioral_synapse_ids trace_ids].freeze
              DELIVERY_FIELDS = [*SOURCE_IDS, :agent_id, :delivery_status, :response_id].freeze
              CORRELATION = %i[conversation_id exchange_id].freeze
              RECEIPT_FIELDS = [*SOURCE_IDS, *CORRELATION, :identity, :agent_id, :advisory_id, :delivery_status, :response_id].freeze

              # Older clients recorded identity and exchange without an
              # agent or delivery envelope. Never downgrade a partial envelope.
              def self.legacy?(agent_id:, applied:, **)
                agent_id.nil? && (applied.nil? || (applied.is_a?(Hash) && !applied.keys.intersect?(DELIVERY_FIELDS)))
              end

              def initialize(identity:, agent_id:, **)
                @scope = { identity: identity, agent_id: agent_id }
                @index = {}
              end

              def record(advisory_id:, advisory_types:, applied:, identity: @scope[:identity], **)
                id = advisory_id.to_s
                types = Array(advisory_types).map { |type| type.to_s.dup.freeze }.uniq
                return false if id.strip.empty? || types.empty?
                return false unless types.all? { |type| Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants.advisory_type?(type: type) }

                legacy = self.class.legacy?(agent_id: @scope[:agent_id], applied: applied)
                owner = identity || (applied&.dig(:identity) if legacy)
                owner = owner.to_s.dup.freeze unless owner.nil?
                return false unless valid_receipt?(id: id, applied: applied, owner: owner, legacy: legacy)

                policy = Legion::Extensions::Agentic::Social.settings[:calibration]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
                now = Time.now.utc
                @index.delete_if do |_key, receipt|
                  receipt.delete(:applied) if receipt[:expires_at] <= now
                  receipt[:forget_at] <= now
                end
                return false if @index.key?(id) || @index.length >= policy[:max_advisories]

                # A shorter grading window must not reopen a consumed delivery
                # for replay. Both deadlines are fixed when the receipt arrives.
                retention = Legion::Extensions::Agentic::Social::REPLAY_WINDOW_SECONDS
                @index[id] = { types: types.freeze, applied: snapshot(applied), owner: owner, legacy: legacy,
                               expires_at: now + policy[:advisory_ttl_seconds], forget_at: now + retention }
                true
              end

              def match(observation:, legacy_only: false, **)
                return unless observation[:agent_id]&.to_s == @scope[:agent_id]
                return if duplicate_feedback?(observation[:feedback_id])

                id = observation[:advisory_id]&.to_s
                return if id.nil? && @scope[:agent_id]

                now = Time.now.utc
                if id
                  entry = @index[id]
                  return unless matches?(id: id, entry: entry, observation: observation, now: now)
                  return if legacy_only && !entry[:legacy]

                  return entry
                end

                matches = @index.filter_map do |key, entry|
                  entry if matches?(id: key, entry: entry, observation: observation, now: now)
                end
                matches.first if matches.one? && matches.first[:legacy]
              end

              def consume!(receipt:, feedback_id: nil, **)
                receipt[:consumed] = true
                receipt[:feedback_id] = feedback_id.to_s.dup.freeze if feedback_id
                receipt.delete(:applied)
              end

              # A rejected claim must not reserve a receipt slot for a
              # corrected retry. The owner still serializes access.
              def drop(advisory_id:, **)
                @index.delete(advisory_id.to_s)
              end

              private

              def matches?(id:, entry:, observation:, now:)
                return false unless entry && !entry[:consumed] && entry[:expires_at] > now
                return false unless entry[:owner] == observation[:identity]&.to_s

                correlated?(id, entry[:applied] || {}, observation)
              end

              def duplicate_feedback?(id)
                return false if id.nil?

                id.to_s.strip.empty? || @index.values.any? { |row| row[:feedback_id] == id.to_s }
              end

              def valid_receipt?(id:, applied:, owner:, legacy:)
                return false if owner && owner.strip.empty?
                return false if @scope[:identity] && owner != @scope[:identity]
                return legacy if applied.nil?
                return false unless applied.is_a?(Hash) && applied.keys.all?(Symbol)
                return false if applied[:advisory_id] && applied[:advisory_id].to_s != id
                return false if applied[:identity] && applied[:identity].to_s != owner

                legacy || valid_delivery?(applied: applied, owner: owner)
              end

              def valid_delivery?(applied:, owner:)
                return false unless owner == @scope[:identity]
                return false if @scope.any? { |key, value| applied[key] && applied[key].to_s != value }
                return false unless %w[sent returned acknowledged].include?(applied[:delivery_status].to_s)
                return false unless valid_identifiers?(applied)

                SOURCE_IDS.any? { |field| applied[field]&.any? }
              end

              def valid_identifiers?(applied)
                references = applied.slice(*CORRELATION, :response_id).compact.values
                return false unless references.all? { |ref| ref.is_a?(String) && !ref.strip.empty? }

                applied.slice(*SOURCE_IDS).compact.values.all? do |ids|
                  ids.is_a?(Array) && ids.all? { |sid| sid.is_a?(String) && !sid.strip.empty? }
                end
              end

              def snapshot(applied)
                return unless applied

                fields = @scope[:identity] ? applied.slice(*RECEIPT_FIELDS) : applied
                fields.transform_values do |value|
                  case value
                  when Array then value.map { |item| item.is_a?(String) ? item.dup.freeze : item }.freeze
                  when String then value.dup.freeze
                  else value
                  end
                end.freeze
              end

              def correlated?(id, applied, observation)
                return false unless CORRELATION.all? do |field|
                  expected = applied[field]&.to_s
                  observation[field]&.to_s == expected && (expected.nil? || !expected.strip.empty?)
                end
                return false if observation[:response_id] && observation[:response_id].to_s != applied[:response_id]&.to_s
                return false if observation[:response_exchange_id] && observation[:response_exchange_id].to_s != applied[:exchange_id]&.to_s

                reply = observation[:in_reply_to]
                reply.nil? || [id, applied[:exchange_id], applied[:response_id]].compact.map(&:to_s).include?(reply.to_s)
              end
            end
          end
        end
      end
    end
  end
end
