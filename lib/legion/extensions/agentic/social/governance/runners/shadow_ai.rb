# frozen_string_literal: true

require 'bundler'
require 'legion/logging'
require 'legion/llm/call/registry'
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
              include Legion::Logging::Helper
              extend self
              include Legion::Data::Helper

              def scan_unregistered_extensions(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} source=bundle")
                installed = Bundler.load.specs.filter_map { |spec| spec.name if spec.name.start_with?('lex-') }
                unless data_connected?
                  log.warn("[governance] action=#{__method__} reason=registry_disconnected")
                  return { installed: installed.size, registered: 0, unregistered: [], source: :unavailable, reason: 'Registry disconnected' }
                end

                registered = Legion::Data::Model::ExtensionRegistry.select_map(:name)
                reply = { installed: installed.size, registered: registered.size, unregistered: installed - registered }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[governance] action=#{__method__} unregistered=#{reply[:unregistered].size}") if reply[:unregistered].any?
                log.info("[governance] action=#{__method__} checked=#{installed.size} missing=#{reply[:unregistered].size} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue Bundler::BundlerError, Sequel::Error, IOError, SystemCallError => e
                handle_exception(e, level: :warn, operation: :scan_unregistered_extensions)
                { installed: 0, registered: 0, unregistered: [], scan_failed: true, error: :registry_unavailable }
              end

              def check_llm_bypass_indicators(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} source=provider_registry")
                providers = Legion::LLM::Call::Registry.available
                indicators = []
                indicators << :direct_openai_key if ENV.key?('OPENAI_API_KEY') && !providers.include?(:openai)
                indicators << :direct_anthropic_key if ENV.key?('ANTHROPIC_API_KEY') && !providers.include?(:anthropic)
                reply = { indicators: indicators, bypassed: !indicators.empty? }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[governance] action=#{__method__} indicators=#{indicators.size}") if indicators.any?
                log.info("[governance] action=#{__method__} indicators=#{indicators.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def check_airb_compliance(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} source=active_workers")
                unless data_connected?
                  log.debug('[governance:shadow_ai] AIRB compliance check unavailable — shared data disconnected')
                  log.warn("[governance] action=#{__method__} reason=shared_data_disconnected")
                  return { checked: 0, source: :unavailable, reason: 'Shared data disconnected' }
                end

                # The default DigitalWorker schema has no AIRB status. Missing
                # approval data is not evidence that every worker is compliant.
                unless Legion::Data::Model::DigitalWorker.columns.include?(:airb_status)
                  log.warn("[governance] action=#{__method__} reason=worker_approval_status_unavailable")
                  return { checked: 0, source: :unavailable, reason: 'Worker approval status unavailable' }
                end

                workers = Legion::Data::Model::DigitalWorker.where(lifecycle_state: 'active').all
                non_compliant = workers.select do |worker|
                  %w[high critical].include?(worker.risk_tier) && worker.airb_status != 'approved'
                end

                reply = { checked: workers.size, compliant: workers.size - non_compliant.size,
                  non_compliant: non_compliant.map(&:worker_id) }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[governance] action=#{__method__} non_compliant=#{non_compliant.size}") if non_compliant.any?
                log.info("[governance] action=#{__method__} checked=#{workers.size} failed=#{non_compliant.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue Sequel::Error => e
                handle_exception(e, level: :warn, operation: :check_airb_compliance)
                { checked: 0, scan_failed: true, error: :compliance_unavailable }
              end

              def full_scan(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} checks=3")
                extensions = scan_unregistered_extensions
                bypass = check_llm_bypass_indicators
                compliance = check_airb_compliance

                has_issues = extensions[:scan_failed] || extensions[:unregistered].any? ||
                             bypass[:bypassed] || compliance[:scan_failed] || Array(compliance[:non_compliant]).any?
                emit_shadow_event(extensions: extensions, bypass: bypass, compliance: compliance) if has_issues

                reply = { extensions: extensions, bypass: bypass, compliance: compliance, issues_found: has_issues }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[governance] action=#{__method__} issues_found=true") if has_issues
                log.info("[governance] action=#{__method__} issues=#{has_issues == true} duration_ms=#{elapsed_ms.round(3)}")
                reply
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
