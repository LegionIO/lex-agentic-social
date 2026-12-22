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
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} custom_quorum=#{!council_size.nil?}")
                unless Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.valid_category?(category)
                  log.warn("[governance] action=#{__method__} reason=invalid_category")
                  return { error: :invalid_category, valid: Legion::Extensions::Agentic::Social::Governance::Helpers::Layers::PROPOSAL_CATEGORIES }
                end

                id = proposal_store.create(category: category, description: description, proposer: proposer, council_size: council_size)
                unless id
                  log.warn("[governance] action=#{__method__} reason=invalid_council_size")
                  return { error: :invalid_council_size }
                end

                log.info "[governance] proposal created: id=#{id[0..7]} category=#{category} proposer=#{proposer}"
                reply = { proposal_id: id, category: category, status: :open }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} status=open duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def vote_on_proposal(proposal_id:, voter:, approve:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                result = proposal_store.vote(proposal_id, voter: voter, approve: approve)
                reply = case result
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
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[governance] action=#{__method__} reason=#{reply[:error]}") if reply[:error]
                log.info("[governance] action=#{__method__} voted=#{reply[:voted] == true} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def get_proposal(proposal_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                prop = proposal_store.get(proposal_id)
                log.debug "[governance] get: proposal=#{proposal_id[0..7]} found=#{!prop.nil?}"
                reply = prop ? { found: true, proposal: prop } : { found: false }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} found=#{reply[:found]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def open_proposals(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                props = proposal_store.open_proposals
                log.debug "[governance] open proposals: count=#{props.size}"
                reply = { proposals: props, count: props.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def timeout_proposals(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                open = proposal_store.open_proposals
                now = Time.now.utc
                timed = open.select do |proposal|
                  Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.vote_expired?(proposal: proposal, now: now)
                end
                timed.each { |p| proposal_store.resolve_timed_out(p[:proposal_id]) }
                timed_ids = timed.map { |p| p[:proposal_id] }
                log.debug "[governance] vote timeout sweep: open=#{open.size} timed_out=#{timed.size}"
                reply = { checked: open.size, timed_out: timed.size, timed_out_ids: timed_ids }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} checked=#{open.size} timed_out=#{timed.size} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def review_transition(action:, authority: nil, context: {}, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[governance] action=#{__method__} layer=agent_validation")
                log.info "[governance] review_transition: action=#{action} authority=#{authority}"
                reply = validate_action(layer: :agent_validation, action: action, _context: context)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} allowed=#{reply[:allowed]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def validate_action(layer:, action: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                unless Legion::Extensions::Agentic::Social::Governance::Helpers::Layers.valid_layer?(layer)
                  log.warn("[governance] action=#{__method__} reason=invalid_layer")
                  return { error: :invalid_layer }
                end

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
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[governance] action=#{__method__} allowed=#{result[:allowed]} reason=#{result[:reason]} duration_ms=#{elapsed_ms.round(3)}")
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
