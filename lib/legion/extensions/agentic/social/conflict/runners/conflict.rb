# frozen_string_literal: true

require 'time'
require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/logging/helper'
require 'legion/extensions/agentic/social/conflict/helpers/severity'
require 'legion/extensions/agentic/social/conflict/helpers/conflict_log'
require 'legion/extensions/agentic/social/conflict/helpers/llm_enhancer'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          module Runners
            module Conflict
              include Legion::Logging::Helper
              extend self

              def register_conflict(parties:, severity:, description:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[conflict] action=#{__method__} parties=#{parties.is_a?(Array) ? parties.size : :invalid}")
                unless Legion::Extensions::Agentic::Social::Conflict::Helpers::Severity.valid_level?(severity)
                  log.warn("[conflict] action=#{__method__} reason=invalid_severity")
                  return { error: :invalid_severity, valid: Legion::Extensions::Agentic::Social::Conflict::Helpers::Severity::LEVELS }
                end

                id = conflict_log.record(parties: parties, severity: severity, description: description)
                conflict = conflict_log.get(id)
                conflict_log.evict
                log.info "[conflict] registered: id=#{id[0..7]} severity=#{severity} posture=#{conflict[:posture]} party_count=#{parties.size}"
                reply = { conflict_id: id, severity: severity, posture: conflict[:posture] }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conflict] action=#{__method__} registered=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def add_exchange(conflict_id:, speaker:, message:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = conflict_log.add_exchange(conflict_id, speaker: speaker, message: message)
                reply = if result
                          log.debug "[conflict] exchange: id=#{conflict_id[0..7]} speaker=#{speaker}"
                          { recorded: true }
                        else
                          log.debug "[conflict] exchange failed: id=#{conflict_id[0..7]} not found"
                          { error: :not_found }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[conflict] action=#{__method__} reason=not_found") unless result
                log.info("[conflict] action=#{__method__} recorded=#{!result.nil?} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def resolve_conflict(conflict_id:, outcome:, resolution_notes: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[conflict] action=#{__method__} notes_supplied=#{!resolution_notes.nil?}")
                conflict = conflict_log.get(conflict_id)
                unless conflict
                  log.debug "[conflict] resolve failed: id=#{conflict_id[0..7]} not found"
                  log.warn("[conflict] action=#{__method__} reason=not_found")
                  return { error: :not_found }
                end

                if resolution_notes.nil?
                  llm_result = Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer.suggest_resolution(
                    description: conflict[:description],
                    severity:    conflict[:severity],
                    exchanges:   conflict[:exchanges]
                  )
                  resolution_notes = llm_result[:resolution_notes] if llm_result
                end

                result = conflict_log.resolve(conflict_id, outcome: outcome, resolution_notes: resolution_notes)
                reply = if result
                          log.info "[conflict] resolved: id=#{conflict_id[0..7]} outcome=#{outcome}"
                          { resolved: true, outcome: outcome }
                        else
                          log.debug "[conflict] resolve failed: id=#{conflict_id[0..7]} not found"
                          { error: :not_found }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[conflict] action=#{__method__} reason=not_found") unless result
                log.info("[conflict] action=#{__method__} resolved=#{!result.nil?} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def get_conflict(conflict_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                conflict = conflict_log.get(conflict_id)
                log.debug "[conflict] get: id=#{conflict_id[0..7]} found=#{!conflict.nil?}"
                reply = conflict ? { found: true, conflict: conflict } : { found: false }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conflict] action=#{__method__} found=#{reply[:found]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def active_conflicts(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                conflicts = conflict_log.active_conflicts
                log.debug "[conflict] active: count=#{conflicts.size}"
                reply = { conflicts: conflicts, count: conflicts.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conflict] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def check_stale_conflicts(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                policy = Legion::Extensions::Agentic::Social.settings[:conflict]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.conflict!(policy: policy)
                timeout = policy[:stale_timeout_seconds]
                active = conflict_log.active_conflicts
                stale = active.select { |conflict| conflict_age_seconds(conflict) > timeout }
                stale.each do |c|
                  analysis = Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer.analyze_stale_conflict(
                    description:    c[:description],
                    severity:       c[:severity],
                    age_hours:      conflict_age_seconds(c) / 3600.0,
                    exchange_count: c[:exchanges].size
                  )
                  message = if analysis
                              "conflict marked stale — #{analysis[:analysis]} (recommendation: #{analysis[:recommendation]})"
                            else
                              "conflict marked stale — no resolution after #{timeout} seconds"
                            end

                  conflict_log.add_exchange(c[:conflict_id], speaker: :system, message: message)
                end
                stale_ids = stale.map { |c| c[:conflict_id] }
                log.debug "[conflict] stale check: active=#{active.size} stale=#{stale.size}"
                reply = { checked: active.size, stale_count: stale.size, stale_ids: stale_ids }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conflict] action=#{__method__} checked=#{active.size} stale=#{stale.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def recommended_posture(severity:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                posture = Legion::Extensions::Agentic::Social::Conflict::Helpers::Severity.recommended_posture(severity)
                log.debug "[conflict] posture: severity=#{severity} posture=#{posture}"
                reply = { severity: severity, posture: posture }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[conflict] action=#{__method__} posture=#{posture} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def conflict_log
                @conflict_log ||= Legion::Extensions::Agentic::Social::Conflict::Helpers::ConflictLog.new
              end

              def conflict_age_seconds(conflict)
                created_at = conflict[:created_at]
                created_at = Time.parse(created_at) if created_at.is_a?(String)
                Time.now.utc - created_at
              end
            end
          end
        end
      end
    end
  end
end
