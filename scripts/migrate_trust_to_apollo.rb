#!/usr/bin/env ruby
# frozen_string_literal: true

# One-time operator command. Data owns legacy rows; only acknowledged,
# unchanged rows are removed after the knowledge store accepts the batch.
# Usage: bundle exec ruby scripts/migrate_trust_to_apollo.rb

require 'time'
require 'timeout'
require 'legion/json'
require 'legion/data/local'
require 'legion/data/helper'

module Legion
  module Extensions
    module Agentic
      module Social
        module Trust
          module Migration
            class << self
              include Legion::Data::Helper

              def run(store: nil, **)
                unless local_data_connected?
                  log.warn('[migrate_trust] action=run reason=local_data_disconnected')
                  return { success: false, migrated: 0, removed: 0, reason: :local_data_disconnected }
                end

                store ||= Legion::Apollo::Local if defined?(Legion::Apollo::Local)
                unless store
                  log.warn('[migrate_trust] action=run reason=knowledge_store_unavailable')
                  return { success: false, migrated: 0, removed: 0, reason: :knowledge_store_unavailable }
                end

                require 'legion/extensions/agentic/social/trust/models/trust_entry'
                rows = Legion::Data::Model::Local::Social::TrustEntry.legacy_rows
                log.info("[migrate_trust] action=run rows=#{rows.size}")
                migrated = rows.count { |row| transfer(row: row, store: store) }
                unless migrated == rows.size
                  log.error("[migrate_trust] action=run reason=unacknowledged_rows migrated=#{migrated} total=#{rows.size}")
                  return { success: false, migrated: migrated, removed: 0, reason: :unacknowledged_rows }
                end

                removed = Legion::Data::Model::Local::Social::TrustEntry.delete_legacy_rows(rows: rows)
                success = removed == rows.size
                log.warn('[migrate_trust] action=run reason=source_changed') unless success
                log.info("[migrate_trust] action=run complete=#{success} migrated=#{migrated} removed=#{removed}")
                { success: success, migrated: migrated, removed: removed, reason: success ? nil : :source_changed }
              rescue ::Sequel::Error, ::IOError, ::SystemCallError, ::Timeout::Error => e
                failure = ::IOError.new('Legacy trust migration storage failed')
                failure.set_backtrace(Array(e.backtrace_locations).first(8).map do |frame|
                  "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'"
                end)
                handle_exception(failure, level: :error, handled: false, operation: :migrate_trust, source_class: e.class.name)
                raise failure, cause: nil
              end

              def transfer(row:, store:, **)
                log.debug('[migrate_trust] action=transfer phase=start')
                result = store.upsert(content: content(row: row),
                                      tags: ['trust', 'trust_entry', row[:agent_id].to_s, row[:domain].to_s],
                                      source_channel: 'migration', confidence: 0.9)
                return true if result.is_a?(Hash) && result[:success] == true

                log.error('[migrate_trust] action=transfer reason=unacknowledged_write')
                false
              rescue ::Sequel::Error, ::IOError, ::SystemCallError, ::Timeout::Error => e
                failure = ::IOError.new('Legacy trust entry migration failed')
                failure.set_backtrace(Array(e.backtrace_locations).first(8).map do |frame|
                  "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'"
                end)
                handle_exception(failure, level: :error, operation: :migrate_trust_entry, source_class: e.class.name)
                false
              end

              def content(row:, **)
                Legion::JSON.dump({
                                    agent_id: row[:agent_id], domain: row[:domain],
                                    dimensions: { reliability: row[:reliability].to_f, competence: row[:competence].to_f,
                                                  integrity: row[:integrity].to_f, benevolence: row[:benevolence].to_f },
                                    composite: row[:composite].to_f, interaction_count: row[:interaction_count].to_i,
                                    positive_count: row[:positive_count].to_i, negative_count: row[:negative_count].to_i,
                                    last_interaction: row[:last_interaction]&.iso8601, created_at: row[:created_at]&.iso8601
                                  })
              end
            end
          end
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require 'legion'
  exit(Legion::Extensions::Agentic::Social::Trust::Migration.run[:success] ? 0 : 1)
end
