# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/governance/helpers/proposal'

module Legion
  module Extensions
    module Agentic
      module Social
        module Governance
          module Runners
            module Governance
              extend self
              include Legion::Logging::Helper

              def create_proposal(category:, description:, proposer:, council_size: nil, **)
                unless Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.valid_category?(category)
                  return { error: :invalid_category, valid: Legion::Extensions::Agentic::Social::Governance::Helpers::Layers::PROPOSAL_CATEGORIES }
                end

                id = proposal_store.create(category: category, description: description, proposer: proposer, council_size: council_size)
                return { error: :invalid_council_size } unless id

                log.info "[governance] proposal created: id=#{id[0..7]} category=#{category} proposer=#{proposer}"
                { proposal_id: id, category: category, status: :open }
              end

              def vote_on_proposal(proposal_id:, voter:, approve:, **)
                result = proposal_store.vote(proposal_id, voter: voter, approve: approve)
                case result
                when nil
                  log.debug "[governance] vote failed: proposal=#{proposal_id[0..7]} not found or closed"
                  { error: :not_found_or_closed }
                when :timed_out
                  { error: :timed_out }
                when :already_voted
                  log.debug "[governance] vote failed: proposal=#{proposal_id[0..7]} voter=#{voter} already voted"
                  { error: :already_voted }
                else
                  log.info "[governance] vote: proposal=#{proposal_id[0..7]} voter=#{voter} approve=#{approve} resolution=#{result}"
                  { voted: true, resolution: result }
                end
              end

              def get_proposal(proposal_id:, **)
                prop = proposal_store.get(proposal_id)
                log.debug "[governance] get: proposal=#{proposal_id[0..7]} found=#{!prop.nil?}"
                prop ? { found: true, proposal: prop } : { found: false }
              end

              def open_proposals(**)
                props = proposal_store.open_proposals
                log.debug "[governance] open proposals: count=#{props.size}"
                { proposals: props, count: props.size }
              end

              def timeout_proposals(**)
                open = proposal_store.open_proposals
                now = Time.now.utc
                timed = open.select do |proposal|
                  Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.vote_expired?(proposal: proposal, now: now)
                end
                timed.each { |p| proposal_store.resolve_timed_out(p[:proposal_id]) }
                timed_ids = timed.map { |p| p[:proposal_id] }
                log.debug "[governance] vote timeout sweep: open=#{open.size} timed_out=#{timed.size}"
                { checked: open.size, timed_out: timed.size, timed_out_ids: timed_ids }
              end

              def review_transition(action:, authority: nil, context: {}, **)
                log.info "[governance] review_transition: action=#{action} authority=#{authority}"
                validate_action(layer: :agent_validation, action: action, _context: context)
              end

              def validate_action(layer:, action: nil, **)
                return { error: :invalid_layer } unless Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.valid_layer?(layer)

                log.info "[governance] validating action=#{action} layer=#{layer}"
                result = case layer
                         when :agent_validation
                           { allowed: true, layer: layer, reason: :self_validated }
                         when :anomaly_detection
                           { allowed: true, layer: layer, reason: :no_anomaly }
                         when :human_deliberation
                           { allowed: false, layer: layer, reason: :requires_human_approval }
                         when :transparency
                           { allowed: true, layer: layer, reason: :logged, audit_required: true }
                         end
                log.debug "[governance] validate: layer=#{layer} allowed=#{result[:allowed]} reason=#{result[:reason]}"
                result
              end

              private

              def proposal_store
                @proposal_store ||= Legion::Extensions::Agentic::Social::Governance::Helpers::Proposal.new
              end
            end
          end
        end
      end
    end
  end
end
