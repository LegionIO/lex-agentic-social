# frozen_string_literal: true

require 'legion/data/local'

module Legion
  module Data
    module Model
      module Local
        module Social
          # Named fixture owner for serialized TrustMap rows in disposable stores.
          class Snapshot < Legion::Data::Local.model(:entries)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local

            def self.snapshot_rows(**)
              on.all
            end

            def self.write_snapshot(content:, tags:, **)
              on.insert(content: content, tags: tags)
            end

            def self.snapshot_count(**)
              on.count
            end
          end
        end
      end
    end
  end
end
