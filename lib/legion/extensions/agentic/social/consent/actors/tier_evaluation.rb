# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/social/helpers/settings_validation'

module Legion
  module Extensions
    module Agentic
      module Social
        module Consent
          module Actor
            class TierEvaluation < Legion::Extensions::Actors::Every
              def runner_class
                Legion::Extensions::Agentic::Social::Consent::Runners::Consent
              end

              def runner_function
                'evaluate_and_apply_tiers'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:consent]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.consent!(policy: policy)
                policy[:evaluation_interval_seconds]
              end

              def run_now?
                false
              end

              def use_runner?
                false
              end

              def check_subtask?
                false
              end

              def generate_task?
                false
              end
            end
          end
        end
      end
    end
  end
end
