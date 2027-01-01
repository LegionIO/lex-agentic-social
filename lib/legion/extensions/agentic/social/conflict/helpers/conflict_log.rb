# frozen_string_literal: true

require 'legion/logging/helper'

require 'securerandom'

module Legion
  module Extensions
    module Agentic
      module Social
        module Conflict
          module Helpers
            class ConflictLog
              include Legion::Logging::Helper

              MAX_CONFLICTS = 1000
              RESOLVED_RETENTION_DAYS = 30

              attr_reader :conflicts

              def initialize
                @conflicts = {}
              end

              def record(parties:, severity:, description:, posture: nil)
                log.debug("[conflict] action=#{__method__} phase=start")
                id = SecureRandom.uuid
                @conflicts[id] = {
                  conflict_id: id,
                  parties:     parties,
                  severity:    severity,
                  posture:     posture || Severity.recommended_posture(severity),
                  description: description,
                  status:      :active,
                  outcome:     nil,
                  created_at:  Time.now.utc,
                  resolved_at: nil,
                  exchanges:   []
                }
                id
              end

              def add_exchange(conflict_id, speaker:, message:)
                log.debug("[conflict] action=#{__method__} phase=start")
                conflict = @conflicts[conflict_id]
                return nil unless conflict

                conflict[:exchanges] << { speaker: speaker, message: message, at: Time.now.utc }
              end

              def resolve(conflict_id, outcome:, resolution_notes: nil)
                log.debug("[conflict] action=#{__method__} phase=start")
                conflict = @conflicts[conflict_id]
                return nil unless conflict

                conflict[:status] = :resolved
                conflict[:outcome] = outcome
                conflict[:resolution_notes] = resolution_notes
                conflict[:resolved_at] = Time.now.utc
                conflict
              end

              def active_conflicts
                @conflicts.values.select { |c| c[:status] == :active }
              end

              def get(conflict_id)
                @conflicts[conflict_id]
              end

              def count
                @conflicts.size
              end

              def evict
                log.debug("[conflict] action=#{__method__} phase=start")
                evict_expired_resolved
                evict_overflow
              end

              def evict_expired_resolved
                cutoff = Time.now.utc - (RESOLVED_RETENTION_DAYS * 86_400)
                @conflicts.reject! do |_id, conflict|
                  conflict[:status] == :resolved && conflict[:resolved_at] && conflict[:resolved_at] < cutoff
                end
              end

              def evict_overflow
                excess = @conflicts.size - MAX_CONFLICTS
                return unless excess.positive?

                # Evict oldest resolved conflicts first, then oldest active
                ordered = @conflicts.sort_by do |_id, conflict|
                  [conflict[:status] == :resolved ? 0 : 1, conflict[:resolved_at] || conflict[:created_at]]
                end
                ordered.first(excess).map(&:first).each { |id| @conflicts.delete(id) }
                nil
              end
            end
          end
        end
      end
    end
  end
end
