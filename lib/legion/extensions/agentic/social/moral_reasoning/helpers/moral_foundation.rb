# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module MoralReasoning
          module Helpers
            class MoralFoundation
              include Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants

              attr_reader :id, :weight, :sensitivity

              def initialize(id:, weight: nil, sensitivity: nil, **)
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                weight = policy[:default_weight] if weight.nil?
                sensitivity = policy[:default_sensitivity] if sensitivity.nil?
                @id          = id
                @weight      = weight.clamp(WEIGHT_FLOOR, WEIGHT_CEILING)
                @sensitivity = sensitivity.clamp(0.0, 1.0)
              end

              def reinforce(amount: 1.0, **)
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                @weight = (@weight + (amount * policy[:reinforcement_rate])).clamp(WEIGHT_FLOOR, WEIGHT_CEILING)
              end

              def weaken(amount: 1.0, **)
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                @weight = (@weight - (amount * policy[:reinforcement_rate])).clamp(WEIGHT_FLOOR, WEIGHT_CEILING)
              end

              def decay(**)
                policy = Legion::Extensions::Agentic::Social.settings[:moral_reasoning]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.moral_reasoning!(policy: policy)
                @weight = (@weight - policy[:decay_rate]).clamp(WEIGHT_FLOOR, WEIGHT_CEILING)
              end

              def to_h
                {
                  id:          @id,
                  weight:      @weight,
                  sensitivity: @sensitivity
                }
              end
            end
          end
        end
      end
    end
  end
end
