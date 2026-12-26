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
              # Keep the host's actor switch in addition to the operator's
              # explicit consent policy. Discovery must not open the store.
              def self.enabled(value = :_unset, **)
                return super(value) unless value == :_unset
                return false unless super()

                policy = Legion::Extensions::Agentic::Social.settings[:consent]
                policy.is_a?(Hash) && policy[:evaluation_enabled].equal?(true)
              end

              # Older Every implementations start scheduling in initialize,
              # before discovery checks the actor predicate.
              def initialize(**)
                active = enabled?
                log.debug("Consent evaluation enabled=#{active}")
                super if active
              end

              # An already scheduled timer can outlive a settings reload.
              def skip_or_run(**)
                return super() if enabled?

                log.debug('Consent evaluation skipped reason=disabled')
                nil
              end

              def runner_class
                Legion::Extensions::Agentic::Social::Consent::Runners::Consent
              end

              def runner_function
                'evaluate_and_apply_tiers'
              end

              def time
                policy = Legion::Extensions::Agentic::Social.settings[:consent]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.consent!(policy: policy)
                seconds = policy[:evaluation_interval_seconds]
                log.debug("Timer function=#{runner_function} interval_seconds=#{seconds}")
                seconds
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
