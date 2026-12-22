# frozen_string_literal: true

require 'legion/data/local'
require 'legion/data/helper'

module Legion
  module Data
    module Model
      module Local
        module Social
          extend Legion::Data::Helper

          # Disposable adapter for the two serialized fields exercised by TrustMap.
          class Snapshot < Sequel::Model(local_data_connection).Model(:entries)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local
          end
        end
      end
    end
  end
end
