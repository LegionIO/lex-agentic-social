# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/social/consent/helpers/consent_map'

module Legion
  module Extensions
    module Agentic
      module Social
        module Consent
          module Runners
            module Consent
              extend self
              include Legion::Logging::Helper

              def check_consent(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                tier = consent_map.tier(domain: domain)
                log.debug "[consent] check: domain=#{domain} tier=#{tier} allowed=#{tier == :autonomous}"

                reply = {
                  domain:        domain,
                  tier:          tier,
                  allowed:       tier == :autonomous,
                  needs_notify:  tier == :act_notify,
                  needs_consult: tier == :consult,
                  human_only:    tier == :human_only
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} tier=#{tier} allowed=#{tier == :autonomous} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def record_action(domain:, success:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} success=#{success}")
                consent_map.record_outcome(domain: domain, success: success)
                rate = consent_map.success_rate(domain: domain)
                total = consent_map.domains[domain][:total_actions]
                log.info "[consent] action recorded: domain=#{domain} success=#{success} rate=#{rate.round(2)} total=#{total}"

                reply = {
                  domain:       domain,
                  success:      success,
                  success_rate: rate,
                  total:        total
                }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} recorded=true total=#{total} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def evaluate_tier_change(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                recommendation = consent_map.evaluate_promotion(domain: domain)
                current = consent_map.tier(domain: domain)

                result = {
                  domain:         domain,
                  current_tier:   current,
                  recommendation: recommendation,
                  success_rate:   consent_map.success_rate(domain: domain)
                }

                case recommendation
                when :promote
                  result[:proposed_tier] = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.promote(current_tier: current)
                  log.info "[consent] tier change: domain=#{domain} recommend=promote from=#{current} to=#{result[:proposed_tier]}"
                when :demote
                  result[:proposed_tier] = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.demote(current_tier: current)
                  log.warn "[consent] tier change: domain=#{domain} recommend=demote from=#{current} to=#{result[:proposed_tier]}"
                else
                  log.debug "[consent] tier eval: domain=#{domain} current=#{current} recommendation=#{recommendation}"
                end

                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} recommendation=#{recommendation} duration_ms=#{elapsed_ms.round(3)}")
                result
              end

              def apply_tier_change(domain:, new_tier:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} validate=tier")
                unless Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.valid_tier?(tier: new_tier)
                  log.warn("[consent] action=#{__method__} reason=invalid_tier")
                  return { error: :invalid_tier, valid_tiers: Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::TIERS }
                end

                old_tier = consent_map.tier(domain: domain)
                consent_map.change_tier(domain: domain, tier: new_tier)
                changed = old_tier != new_tier
                log.info "[consent] tier applied: domain=#{domain} old=#{old_tier} new=#{new_tier} changed=#{changed}"
                reply = { domain: domain, old_tier: old_tier, new_tier: new_tier, changed: changed }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} changed=#{changed} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def evaluate_all_tiers(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                promotions = []
                demotions = []

                consent_map.domains.each_key do |domain|
                  result = consent_map.evaluate_promotion(domain: domain)
                  promotions << domain if result == :promote
                  demotions << domain if result == :demote
                end

                evaluated = consent_map.domain_count
                log.debug "[consent] tier evaluation sweep: domains=#{evaluated} " \
                          "promotions=#{promotions.size} demotions=#{demotions.size}"

                reply = { evaluated: evaluated, promotions: promotions, demotions: demotions }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} evaluated=#{evaluated} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def request_autonomous_approval(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} target=autonomous")
                map = consent_map
                current_tier = map.tier(domain: domain)

                if current_tier == :autonomous
                  log.debug("[consent] action=#{__method__} reason=already_autonomous")
                  return { requested: false, error: 'already_autonomous' }
                end
                if map.pending?(domain: domain)
                  log.debug("[consent] action=#{__method__} reason=already_pending")
                  return { requested: false, error: 'already_pending' }
                end

                map.request_approval(domain: domain, proposed_tier: :autonomous, requested_by: 'tier_evaluation')

                if defined?(Legion::Events)
                  rate = map.success_rate(domain: domain)
                  total = map.domains[domain][:total_actions]
                  Legion::Events.emit('consent.approval_required', {
                                        domain:        domain,
                                        current_tier:  current_tier,
                                        proposed_tier: :autonomous,
                                        success_rate:  rate,
                                        total_actions: total,
                                        requested_at:  Time.now.utc
                                      })
                end

                reply = { requested: true, domain: domain, current_tier: current_tier, proposed_tier: :autonomous }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} requested=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def approve_promotion(domain:, approved_by:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} check=pending_approval")
                map = consent_map
                unless map.pending?(domain: domain)
                  log.warn("[consent] action=#{__method__} reason=no_pending_approval")
                  return { approved: false, error: 'no_pending_approval' }
                end

                if map.pending_expired?(domain: domain)
                  map.clear_pending!(domain: domain)
                  log.warn("[consent] action=#{__method__} reason=approval_expired")
                  return { approved: false, error: 'approval_expired' }
                end

                pending_tier = map.domains[domain][:pending_tier]
                old_tier = map.tier(domain: domain)
                # Changing tier also consumes the pending request, after validating settings.
                map.change_tier(domain: domain, tier: pending_tier)

                if defined?(Legion::Events)
                  Legion::Events.emit('consent.promotion_approved', {
                                        domain: domain, old_tier: old_tier, new_tier: pending_tier,
                                        approved_by: approved_by, at: Time.now.utc
                                      })
                end

                reply = { approved: true, domain: domain, old_tier: old_tier, new_tier: pending_tier, approved_by: approved_by }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} approved=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reject_promotion(domain:, rejected_by:, reason: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} check=pending_approval")
                map = consent_map
                unless map.pending?(domain: domain)
                  log.warn("[consent] action=#{__method__} reason=no_pending_approval")
                  return { rejected: false, error: 'no_pending_approval' }
                end

                map.clear_pending!(domain: domain)

                if defined?(Legion::Events)
                  Legion::Events.emit('consent.promotion_rejected', {
                                        domain: domain, rejected_by: rejected_by, reason: reason, at: Time.now.utc
                                      })
                end

                reply = { rejected: true, domain: domain, rejected_by: rejected_by, reason: reason }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} rejected=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def expire_pending_approvals(timeout: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} custom_timeout=#{!timeout.nil?}")
                map = consent_map
                expired = 0

                map.domains.each_key do |domain|
                  next unless map.pending?(domain: domain)
                  next unless map.pending_expired?(domain: domain, timeout: timeout)

                  map.clear_pending!(domain: domain)
                  expired += 1
                end

                reply = { expired: expired }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} expired=#{expired} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def evaluate_and_apply_tiers(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[consent] action=#{__method__} policy=approval_required_for_autonomous")
                candidates = evaluate_all_tiers
                applied_promotions = 0
                applied_demotions = 0
                approval_requests = 0

                Array(candidates[:promotions]).each do |domain|
                  current = consent_map.tier(domain: domain)
                  proposed = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.promote(current_tier: current)

                  if proposed == :autonomous
                    result = request_autonomous_approval(domain: domain)
                    approval_requests += 1 if result[:requested]
                  else
                    apply_tier_change(domain: domain, new_tier: proposed)
                    applied_promotions += 1
                  end
                end

                Array(candidates[:demotions]).each do |domain|
                  current = consent_map.tier(domain: domain)
                  proposed = Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.demote(current_tier: current)
                  apply_tier_change(domain: domain, new_tier: proposed)
                  applied_demotions += 1
                end

                expired = expire_pending_approvals

                reply = { evaluated: candidates[:evaluated], applied_promotions: applied_promotions,
                  applied_demotions: applied_demotions, approval_requests: approval_requests,
                  expired_approvals: expired[:expired] }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} evaluated=#{reply[:evaluated]} requests=#{approval_requests} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def consent_status(domain: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                reply = if domain
                          tier = consent_map.tier(domain: domain)
                          total = consent_map.domains.dig(domain, :total_actions).to_i
                          log.debug "[consent] status: domain=#{domain} tier=#{tier} total=#{total}"
                          {
                            domain:       domain,
                            tier:         tier,
                            success_rate: consent_map.success_rate(domain: domain),
                            total:        total,
                            eligible:     consent_map.eligible_for_change?(domain: domain)
                          }
                        else
                          log.debug "[consent] status: domains=#{consent_map.domain_count}"
                          { domains: consent_map.to_h, count: consent_map.domain_count }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[consent] action=#{__method__} filtered=#{!domain.nil?} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def consent_map
                @consent_map ||= Legion::Extensions::Agentic::Social::Consent::Helpers::ConsentMap.new
              end
            end
          end
        end
      end
    end
  end
end
