# frozen_string_literal: true

require 'time'
require 'securerandom'
require 'timeout'
require 'sequel'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/social/governance/helpers/layers'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Helpers
            class Proposal
              include Legion::Logging::Helper

              PROPOSAL_TAG_BASE = %w[governance proposal].freeze

              attr_reader :proposals

              def initialize(**)
                @proposals = {}
                load_from_apollo
              end

              def create(category:, description:, proposer:, council_size: nil, **)
                log.debug("[governance] action=#{__method__} phase=start")
                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                council_size = policy[:min_council_size] if council_size.nil?
                return unless council_size.is_a?(Integer) && council_size >= policy[:min_council_size]

                id = SecureRandom.uuid
                @proposals[id] = {
                  proposal_id:          id,
                  category:             category,
                  description:          description,
                  proposer:             proposer,
                  council_size:         council_size,
                  required_votes:       (council_size * policy[:quorum_fraction]).ceil,
                  vote_timeout_seconds: policy[:vote_timeout_seconds],
                  votes_for:            [],
                  votes_against:        [],
                  status:               :open,
                  created_at:           Time.now.utc,
                  resolved_at:          nil
                }
                save_proposal(id)
                id
              end

              def vote(proposal_id, voter:, approve:, **)
                log.debug("[governance] action=#{__method__} phase=start")
                prop = @proposals[proposal_id]
                return nil unless prop && prop[:status] == :open

                if Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.vote_expired?(proposal: prop)
                  resolve_timed_out(proposal_id)
                  return :timed_out
                end

                # Prevent double-voting
                all_voters = prop[:votes_for] + prop[:votes_against]
                return :already_voted if all_voters.include?(voter)

                if approve
                  prop[:votes_for] << voter
                else
                  prop[:votes_against] << voter
                end

                resolution = check_resolution(proposal_id)
                save_proposal(proposal_id)
                resolution
              end

              def get(proposal_id)
                @proposals[proposal_id]
              end

              def open_proposals
                @proposals.values.select { |p| p[:status] == :open }
              end

              def resolve_timed_out(proposal_id)
                log.debug("[governance] action=#{__method__} phase=start")
                prop = @proposals[proposal_id]
                return nil unless prop && prop[:status] == :open

                prop[:status]      = :timed_out
                prop[:resolved_at] = Time.now.utc
                save_proposal(proposal_id)
                prop
              end

              def load_from_apollo(**)
                # Apollo is optional. Its reference-only component has no store.
                log.debug("[governance] action=#{__method__} phase=start")
                return false unless defined?(Legion::Apollo::Local.started?) && Legion::Apollo::Local.started?

                policy = Legion::Extensions::Agentic::Social.settings[:governance]
                Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.governance!(policy: policy)
                result = Legion::Apollo::Local.query_by_tags(tags: PROPOSAL_TAG_BASE, limit: policy[:proposal_load_limit])
                return false unless result[:success] && result[:results].is_a?(Array)

                result[:results].each { |entry| restore_proposal(entry: entry) }
                @proposals.any?
              rescue IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                handle_exception(e, level: :warn, operation: :load_proposals)
                false
              end

              def restore_proposal(entry:)
                return unless entry.is_a?(Hash) && entry[:access_scope] == 'private' && entry[:content].is_a?(String)

                data = Legion::JSON.load(entry[:content])
                return unless valid_record?(data: data)

                data[:status] = data[:status].to_sym
                data[:created_at] = Time.iso8601(data[:created_at])
                data[:resolved_at] = Time.iso8601(data[:resolved_at].to_s) if data[:resolved_at]

                # Earlier writers used separate exact tags for each status.
                # An older open row cannot revive a resolved decision.
                current = @proposals[data[:proposal_id]]
                return if current && current[:status] != :open

                @proposals[data[:proposal_id]] = data
              rescue Legion::JSON::ParseError, ArgumentError => e
                failure = IOError.new('Invalid council proposal snapshot')
                frame = caller_locations(0, 1).first
                failure.set_backtrace(["#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'"])
                handle_exception(failure, level: :warn, operation: :decode_proposal, source_class: e.class.name)
              end

              def valid_record?(data:)
                return false unless data.is_a?(Hash) && data[:proposal_id].is_a?(String)
                return false unless data[:votes_for].is_a?(Array) && data[:votes_against].is_a?(Array)
                return false unless data[:council_size].is_a?(Integer) && data[:council_size].positive?
                return false unless data[:created_at].is_a?(String) && %w[open approved rejected timed_out].include?(data[:status])

                # Legacy snapshots predate the per-proposal safeguards. Never
                # restore an invalid value as if it were an omitted constraint.
                %i[required_votes vote_timeout_seconds].all? do |key|
                  !data.key?(key) || (data[key].is_a?(Integer) && data[key].positive?)
                end
              end

              def save_proposal(proposal_id)
                return unless defined?(Legion::Apollo::Local.started?) && Legion::Apollo::Local.started?

                proposal = @proposals.fetch(proposal_id)
                snapshot = proposal.merge(created_at: proposal[:created_at].iso8601(6), resolved_at: proposal[:resolved_at]&.iso8601(6))
                # Exact tags identify one decision through its whole lifecycle.
                # Released Apollo and the current host both support this API.
                Legion::Apollo::Local.upsert(
                  content:               Legion::JSON.dump(snapshot),
                  tags:                  PROPOSAL_TAG_BASE + ["category:#{proposal[:category]}", "proposal:#{proposal_id}"],
                  access_scope:          'private',
                  identity_principal_id: nil
                )
              rescue IOError, SystemCallError, Timeout::Error, Sequel::Error => e
                handle_exception(e, level: :warn, operation: :save_proposal)
              end

              def check_resolution(proposal_id)
                prop = @proposals[proposal_id]
                total_votes = prop[:votes_for].size + prop[:votes_against].size

                if Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.quorum_met?(
                  prop[:votes_for].size, prop[:council_size], required_votes: prop[:required_votes]
                )
                  prop[:status] = :approved
                  prop[:resolved_at] = Time.now.utc
                  :approved
                elsif total_votes >= prop[:council_size] || Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.quorum_met?(
                  prop[:votes_against].size, prop[:council_size], required_votes: prop[:required_votes]
                )
                  prop[:status] = :rejected
                  prop[:resolved_at] = Time.now.utc
                  :rejected
                else
                  :pending
                end
              end
            end
          end
        end
      end
    end
  end
end
