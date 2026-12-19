# frozen_string_literal: true

require 'digest/sha2'
require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        # A loaded host must positively identify a peer before a snapshot can
        # use deployment-wide tags. A missing host is ordinary standalone use.
        module SnapshotSubject
          class << self
            include Legion::Logging::Helper

            def attributes(identity:, prefix:, suffix: [], private_data: false, **)
              subject = identity.to_s
              role = subject_role(identity: subject)
              return unless role
              return { tags: prefix + [subject] + suffix } unless role == :partner || private_data

              tags = prefix + ["subject:#{Digest::SHA256.hexdigest(subject)[0, 56]}"] + suffix
              tags << 'partner' if role == :partner
              { tags: tags, source_channel: 'gaia', access_scope: 'private', identity_principal_id: nil }
            end

            private

            def subject_role(identity:)
              return :standalone unless defined?(Legion::Gaia)

              # Remove this compatibility gate when the minimum optional GAIA
              # host is 0.12.0. Older positional lookups treat keywords as a
              # Hash, which silently misclassifies a partner as an ordinary peer.
              return unless defined?(Legion::Gaia::BondRegistry.partner?)

              parameters = Legion::Gaia::BondRegistry.method(:partner?).parameters
              return unless parameters.intersect?([%i[keyreq identity], %i[key identity]])
              return if defined?(Legion::Gaia::BondRegistry.blocked?) && Legion::Gaia::BondRegistry.blocked?(identity: identity)

              case Legion::Gaia::BondRegistry.partner?(identity: identity)
              when true then :partner
              when false then :peer
              end
            rescue IOError, SystemCallError => e
              error = IOError.new('Partner lookup failed')
              frames = e.backtrace_locations || caller_locations(0, 8)
              error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
              handle_exception(error, level: :warn, operation: :social_snapshot_partner, source_class: e.class.name)
              nil
            end
          end
        end
      end
    end
  end
end
