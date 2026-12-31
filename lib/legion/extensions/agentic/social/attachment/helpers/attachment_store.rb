# frozen_string_literal: true

require 'timeout'
require 'sequel'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/snapshot_subject'
require 'legion/extensions/agentic/social/attachment/helpers/attachment_model'

module Legion
  module Extensions
    module Agentic
      module Social
        module Attachment
          module Helpers
            class AttachmentStore
              include Legion::Logging::Helper

              def initialize
                @models = {}
                @dirty  = false
              end

              def get(agent_id)
                @models[agent_id.to_s]
              end

              def get_or_create(agent_id)
                log.debug("[attachment] action=#{__method__} phase=start")
                key = agent_id.to_s
                @models[key] ||= begin
                  @dirty = true
                  Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentModel.new(agent_id: key)
                end
              end

              def all_models
                @models.values
              end

              def dirty?
                @dirty
              end

              def mark_clean!
                @dirty = false
                self
              end

              def to_apollo_entries(**)
                log.debug("[attachment] action=#{__method__} phase=start")
                @models.filter_map do |agent_id, model|
                  attributes = Legion::Extensions::Agentic::Social::SnapshotSubject.attributes(
                    identity: agent_id, prefix: Legion::Extensions::Agentic::Social::Attachment::Helpers::Constants::TAG_PREFIX, private_data: true
                  )
                  attributes&.merge(content: Legion::JSON.dump(model.to_h))
                end
              end

              def from_apollo(store:, **)
                log.debug("[attachment] action=#{__method__} phase=start")
                result = store.query(text: 'bond attachment', tags: %w[bond attachment])
                return false unless result[:success] && result[:results]&.any?

                result[:results].each do |entry|
                  parsed = deserialize(entry[:content])
                  next unless parsed.is_a?(Hash) && parsed[:agent_id]

                  @models[parsed[:agent_id].to_s] = Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentModel.from_h(hash: parsed)
                end
                true
              rescue IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                error = IOError.new('Unable to restore private attachment')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_attachment, source_class: e.class.name)
                false
              end

              def deserialize(content)
                Legion::JSON.load(content)
              rescue Legion::JSON::ParseError => e
                error = e.class.new('Invalid attachment data')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :decode_attachment)
                nil
              end
            end
          end
        end
      end
    end
  end
end
