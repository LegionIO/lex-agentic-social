# frozen_string_literal: true

require 'bundler'
require 'legion/logging'
require 'legion/data/helper'
require 'legion/data/settings'
require 'sequel'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Runners
            module ShadowAi
              extend self
              include Legion::Data::Helper

              def scan_unregistered_extensions(**)
                installed = Bundler.load.specs.filter_map { |spec| spec.name if spec.name.start_with?('lex-') }
                unless data_connected?
                  return { installed: installed.size, registered: 0, unregistered: [], source: :unavailable, reason: 'Registry disconnected' }
                end

                registered = Legion::Data::Model::ExtensionRegistry.select_map(:name)
                { installed: installed.size, registered: registered.size, unregistered: installed - registered }
              rescue Bundler::BundlerError, Sequel::Error, IOError, SystemCallError => e
                handle_exception(e, level: :warn, operation: :scan_unregistered_extensions)
                { installed: 0, registered: 0, unregistered: [], scan_failed: true, error: :registry_unavailable }
              end

              def check_llm_bypass_indicators(**)
                # The optional LLM host registers enabled instances and aliases.
                providers = defined?(Legion::LLM::Call::Registry) ? Legion::LLM::Call::Registry.available : []
                indicators = []
                indicators << :direct_openai_key if ENV.key?('OPENAI_API_KEY') && !providers.include?(:openai)
                indicators << :direct_anthropic_key if ENV.key?('ANTHROPIC_API_KEY') && !providers.include?(:anthropic)
                { indicators: indicators, bypassed: !indicators.empty? }
              end

              def check_airb_compliance(**)
                unless data_connected?
                  log.debug('[governance:shadow_ai] AIRB compliance check unavailable — shared data disconnected')
                  return { checked: 0, source: :unavailable, reason: 'Shared data disconnected' }
                end

                # The default DigitalWorker schema has no AIRB status. Missing
                # approval data is not evidence that every worker is compliant.
                unless Legion::Data::Model::DigitalWorker.columns.include?(:airb_status)
                  return { checked: 0, source: :unavailable, reason: 'Worker approval status unavailable' }
                end

                workers = Legion::Data::Model::DigitalWorker.where(lifecycle_state: 'active').all
                non_compliant = workers.select do |worker|
                  %w[high critical].include?(worker.risk_tier) && worker.airb_status != 'approved'
                end

                { checked: workers.size, compliant: workers.size - non_compliant.size,
                  non_compliant: non_compliant.map(&:worker_id) }
              rescue Sequel::Error => e
                handle_exception(e, level: :warn, operation: :check_airb_compliance)
                { checked: 0, scan_failed: true, error: :compliance_unavailable }
              end

              def full_scan(**)
                extensions = scan_unregistered_extensions
                bypass = check_llm_bypass_indicators
                compliance = check_airb_compliance

                has_issues = extensions[:scan_failed] || extensions[:unregistered].any? ||
                             bypass[:bypassed] || compliance[:scan_failed] || Array(compliance[:non_compliant]).any?
                emit_shadow_event(extensions: extensions, bypass: bypass, compliance: compliance) if has_issues

                { extensions: extensions, bypass: bypass, compliance: compliance, issues_found: has_issues }
              end

              private

              def emit_shadow_event(extensions:, bypass:, compliance:)
                # Standalone scans run without the optional host event bus.
                return unless defined?(Legion::Events)

                Legion::Events.emit('governance.shadow_ai_detected', {
                                      unregistered:  extensions[:unregistered],
                                      bypass:        bypass[:indicators],
                                      non_compliant: compliance[:non_compliant]
                                    })
              end
            end
          end
        end
      end
    end
  end
end
