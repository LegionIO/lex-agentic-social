# frozen_string_literal: true

require 'legion/data/local'

module Legion
  module Data
    module Model
      module Local
        module Social
          # The legacy table remains owned by Data while the migration caller
          # handles knowledge-store acknowledgments and serialized content.
          class TrustEntry < Legion::Data::Local.model(:trust_entries)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local

            def self.legacy_rows(**)
              rows = on.order(:id).all
              log.debug("[trust] action=read_legacy_rows rows=#{rows.size}")
              rows
            end

            def self.delete_legacy_rows(rows:, **)
              unless rows.is_a?(Array) && rows.all? do |row|
                row.is_a?(Hash) && row[:id].is_a?(Integer) && row[:agent_id].is_a?(String) && row[:domain].is_a?(String)
              end
                raise ArgumentError, 'expected observed legacy trust rows'
              end

              records = on
              removed = rows.sum { |row| records.where(row).delete }
              log.info("[trust] action=delete_legacy_rows acknowledged=#{rows.size} removed=#{removed}")
              removed
            end
          end
        end
      end
    end
  end
end
