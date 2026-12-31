# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/social/calibration/helpers/calibration_store'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          module Helpers
            class CalibrationRegistry
              include Legion::Logging::Helper

              def initialize(**)
                @stores = {}
                @mutex  = Mutex.new
              end

              def for(identity:, agent_id: nil, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                key = scope(identity: identity, agent_id: agent_id)
                @mutex.synchronize do
                  @stores[key] ||= Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore.new(
                    agent_id: key.first, identity: key.last
                  )
                end
              end

              def erase_partner!(identity:, agent_id: nil, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                key = scope(identity: identity, agent_id: agent_id)
                @mutex.synchronize { @stores.delete(key)&.erase! }
                true
              end

              def known_identities(agent_id: nil, **)
                @mutex.synchronize { @stores.keys.filter_map { |agent, owner| owner if agent == agent_id&.to_s } }
              end

              def to_apollo_entries_for(identity:, agent_id: nil, **)
                log.debug("[calibration] action=#{__method__} phase=start")
                key = scope(identity: identity, agent_id: agent_id)
                store = @mutex.synchronize { @stores[key] }
                return [] unless store

                store.to_apollo_entries
              end

              def scope(identity:, agent_id:)
                raise ArgumentError, 'identity is required' if identity.to_s.strip.empty?
                raise ArgumentError, 'agent_id cannot be blank' if !agent_id.nil? && agent_id.to_s.strip.empty?

                [agent_id.nil? ? nil : agent_id.to_s.dup.freeze, identity.to_s.dup.freeze].freeze
              end
            end
          end
        end
      end
    end
  end
end
