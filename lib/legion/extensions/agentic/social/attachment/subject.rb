# frozen_string_literal: true

require 'digest/sha2'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_model'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          # A host supplies a verified counterpart, installation and current
          # relationship scope. Nothing here selects or authorizes a partner.
          class Subject
            extend Legion::Logging::Helper

            DIGEST = /\A[0-9a-f]{64}\z/
            FIELDS = %i[scope subject last_event last_channel model].freeze
            MODEL_FIELDS = %i[attachment_strength attachment_style bond_stage separation_tolerance interaction_count].freeze

            def initialize(agent_id:, identity:, scope:, **)
              unless [agent_id, identity].all? { |id| id.is_a?(String) && id.valid_encoding? && !id.strip.empty? } && self.class.digest?(value: scope)
                raise ArgumentError, 'invalid attachment subject'
              end

              @agent_id = agent_id.dup.freeze
              @identity = identity.dup.freeze
              @scope = scope.dup.freeze
              parts = [@agent_id, @identity, @scope]
              @tag = Digest::SHA256.hexdigest(Legion::JSON.generate(parts)).freeze
              # Older native dump used pretty spacing for the same tuple.
              @legacy_tag = Digest::SHA256.hexdigest(Legion::JSON.pretty_generate(parts)).freeze
              freeze
            end

            def inspect
              "#<#{self.class.name}>"
            end

            def self.digest?(value:, **)
              value.is_a?(String) && value.ascii_only? && DIGEST.match?(value)
            end

            def self.valid_snapshot?(snapshot:, scope:, **)
              valid = snapshot.is_a?(Hash) && (snapshot.keys - FIELDS).empty? && snapshot[:scope] == scope &&
                      %i[scope subject last_event].all? { |field| digest?(value: snapshot[field]) } &&
                      (snapshot[:last_channel].nil? || digest?(value: snapshot[:last_channel])) &&
                      valid_model?(model: snapshot[:model])
              log.warn('Attachment snapshot rejected reason=invalid_snapshot') unless valid
              valid
            end

            def self.valid_model?(model:, **)
              return false unless model.is_a?(Hash) && (model.keys - MODEL_FIELDS).empty?
              return false unless model[:interaction_count].is_a?(Integer) && model[:interaction_count].positive?
              return false unless model[:separation_tolerance].is_a?(Integer) && !model[:separation_tolerance].negative?

              strength = model[:attachment_strength]
              return false unless strength.is_a?(Numeric) && strength.real? && strength.finite? && strength.between?(0, 1)

              styles = Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::ATTACHMENT_STYLES
              stages = Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::BOND_STAGES
              styles.any? { |style| style.to_s == model[:attachment_style] } && stages.any? { |stage| stage.to_s == model[:bond_stage] }
            end
            private_class_method :valid_model?

            def matches?(identity:, agent_id:, **)
              identity == @identity && agent_id == @agent_id
            end

            def restore(snapshot:, **)
              return unless self.class.valid_snapshot?(snapshot: snapshot, scope: @scope) && [@tag, @legacy_tag].include?(snapshot[:subject])

              # The original model uses agent_id for the observed counterpart.
              # Never pass the installation's identifier in that position.
              Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentModel.from_h(hash: snapshot[:model].merge(agent_id: @identity))
            end

            def accept(snapshot:, event_id:, channel_id:, direct_address:, **)
              return { success: false, agents_updated: 0, reason: :invalid_event_id } unless self.class.digest?(value: event_id)

              model = if snapshot.nil?
                        Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentModel.new(agent_id: @identity)
                      else
                        restore(snapshot: snapshot)
                      end
              return { success: false, agents_updated: 0, reason: :invalid_snapshot } unless model
              return { success: true, agents_updated: 0, snapshot: snapshot } if snapshot && snapshot[:last_event] == event_id

              policy = Legion::Extensions::Agentic::Social.settings[:attachment]
              Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
              saturation = policy[:frequency_saturation]
              frequency = [model.interaction_count + 1, saturation].min.fdiv(saturation)
              channel = Digest::SHA256.hexdigest(channel_id.to_s) unless channel_id.to_s.strip.empty?
              previous = snapshot&.dig(:last_channel)
              model.update_from_signals(frequency_score: frequency, direct_address_ratio: direct_address == true ? 1.0 : 0.0,
                                        channel_consistency: channel && channel == previous ? 1.0 : 0.0)
              model.update_stage!
              values = model.to_h.slice(*MODEL_FIELDS).merge(attachment_style: model.attachment_style.to_s, bond_stage: model.bond_stage.to_s)
              { success: true, agents_updated: 1, snapshot: { scope: @scope, subject: @tag, last_event: event_id, last_channel: channel, model: values } }
            end

            # Memory has already selected the exact person, generation and
            # project. A stale projection cannot establish a new absence.
            def gap_exceeded?(snapshot:, pattern:, min_intervals:, now:, **)
              return false unless pattern.is_a?(Hash) && pattern[:success] == true && pattern[:last_event_id] == snapshot[:last_event]
              return false unless min_intervals.is_a?(Integer) && min_intervals >= 2 && now.is_a?(Time)

              intervals = pattern[:intervals]
              last = pattern[:last_contact_at]
              return false unless last.is_a?(Time) && last < now
              return false unless valid_intervals?(intervals: intervals, count: pattern[:sample_count], minimum: min_intervals)

              average = intervals.sum.fdiv(intervals.size)
              (now - last) > average * Legion::Extensions::Agentic::Social.settings[:attachment][:absence_gap_multiplier]
            end

            private

            def valid_intervals?(intervals:, count:, minimum:)
              return false unless intervals.is_a?(Array) && count.is_a?(Integer) && count == intervals.size + 1 && intervals.size >= minimum

              intervals.all? { |gap| gap.is_a?(Numeric) && gap.real? && gap.finite? && gap.positive? }
            end
          end
        end
      end
    end
  end
end
