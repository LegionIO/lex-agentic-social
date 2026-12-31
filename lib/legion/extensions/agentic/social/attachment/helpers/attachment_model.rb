# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/extensions/agentic/social/attachment/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          module Helpers
            class AttachmentModel
              include Legion::Logging::Helper

              attr_reader :agent_id, :attachment_strength, :attachment_style,
                          :bond_stage, :separation_tolerance, :interaction_count

              def initialize(agent_id:, **)
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                @agent_id             = agent_id
                @attachment_strength  = 0.0
                @attachment_style     = :secure
                @bond_stage           = :initial
                @separation_tolerance = policy[:base_separation_tolerance] + policy[:separation_tolerance_growth][:initial]
                @interaction_count    = 0
              end

              def update_from_signals(opts = {})
                log.debug("[attachment] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                raw = policy[:strength_weights].sum { |key, weight| opts.fetch(key, 0.0) * weight }

                @attachment_strength = if @interaction_count.zero?
                                         raw.clamp(0.0, 1.0)
                                       else
                                         alpha = policy[:strength_alpha]
                                         ((alpha * raw) + ((1.0 - alpha) * @attachment_strength)).clamp(0.0, 1.0)
                                       end
                @interaction_count += 1
              end

              def update_stage!(**)
                log.debug("[attachment] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                stages = Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::BOND_STAGES
                next_stage = stages.reverse_each.find do |stage|
                  next false if stage == :initial

                  threshold = policy[:stage_thresholds][stage]
                  @interaction_count >= threshold[:interactions] && @attachment_strength >= threshold[:strength]
                end
                @bond_stage = next_stage if next_stage && stages.index(next_stage) > stages.index(@bond_stage)
                @separation_tolerance = policy[:base_separation_tolerance] + policy[:separation_tolerance_growth][@bond_stage]
              end

              def derive_style!(opts = {})
                log.debug("[attachment] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.attachment!(policy: policy)
                frequency_variance    = opts.fetch(:frequency_variance, 0.0)
                reciprocity_imbalance = opts.fetch(:reciprocity_imbalance, 0.0)
                frequency             = opts.fetch(:frequency, 0.0)
                direct_address_ratio  = opts.fetch(:direct_address_ratio, 0.0)
                thresholds = policy[:style_thresholds]
                @attachment_style = if frequency_variance > thresholds[:anxious_frequency_variance] &&
                                       reciprocity_imbalance > thresholds[:anxious_reciprocity_imbalance]
                                      :anxious
                                    elsif frequency < thresholds[:avoidant_frequency] &&
                                          direct_address_ratio < thresholds[:avoidant_direct_address]
                                      :avoidant
                                    else
                                      :secure
                                    end
              end

              def to_h
                { agent_id: @agent_id, attachment_strength: @attachment_strength,
                  attachment_style: @attachment_style, bond_stage: @bond_stage,
                  separation_tolerance: @separation_tolerance, interaction_count: @interaction_count }
              end

              def self.from_h(hash:, **)
                model = new(agent_id: hash[:agent_id])
                model.instance_variable_set(:@attachment_strength, hash[:attachment_strength].to_f)
                styles = Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::ATTACHMENT_STYLES
                stages = Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::BOND_STAGES
                style = styles.find { |value| value.to_s == hash[:attachment_style].to_s }
                stage = stages.find { |value| value.to_s == hash[:bond_stage].to_s }
                model.instance_variable_set(:@attachment_style, style) if style
                model.instance_variable_set(:@bond_stage, stage) if stage
                if hash[:separation_tolerance]
                  model.instance_variable_set(:@separation_tolerance, hash[:separation_tolerance].to_i)
                else
                  policy = Legion::Extensions::Agentic::Social.settings[:attachment]
                  tolerance = policy[:base_separation_tolerance] + policy[:separation_tolerance_growth][model.bond_stage]
                  model.instance_variable_set(:@separation_tolerance, tolerance)
                end
                model.instance_variable_set(:@interaction_count, hash[:interaction_count].to_i)
                model
              end
            end
          end
        end
      end
    end
  end
end
