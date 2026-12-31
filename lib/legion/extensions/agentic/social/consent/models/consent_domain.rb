# frozen_string_literal: true

require 'legion/data/local'

module Legion
  module Data
    module Model
      module Local
        module Social
          class ConsentDomain < Legion::Data::Local.model(:consent_domains)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local

            def self.domain_rows(domain_key: nil, **)
              records = on
              records = records.where(domain_key: domain_key) unless domain_key.nil?
              rows = records.all
              log.debug("[consent] action=read_domains rows=#{rows.size}")
              rows
            end

            def self.domain_record(domain_key:, **)
              row = on.where(domain_key: domain_key).first
              log.debug("[consent] action=read_domain found=#{!row.nil?}")
              row
            end

            def self.domain_count(**)
              on.count
            end

            def self.write_domain(domain_key:, tier: 'consult', success_count: 0, failure_count: 0, total_actions: 0,
                                  last_changed_at: nil, history: nil, **)
              row = { domain_key: domain_key, tier: tier, success_count: success_count, failure_count: failure_count,
                      total_actions: total_actions, last_changed_at: last_changed_at, history: history }
              id = on.insert_conflict(target: :domain_key, update: row.except(:domain_key)).insert(row)
              log.info('[consent] action=write_domain recorded=true')
              id
            end
          end
        end
      end
    end
  end
end
