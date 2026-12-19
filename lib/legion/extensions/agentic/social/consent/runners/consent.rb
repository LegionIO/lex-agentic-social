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
                tier = consent_map.tier(domain: domain)
                log.debug "[consent] check: domain=#{domain} tier=#{tier} allowed=#{tier == :autonomous}"

                {
                  domain:        domain,
                  tier:          tier,
                  allowed:       tier == :autonomous,
                  needs_notify:  tier == :act_notify,
                  needs_consult: tier == :consult,
                  human_only:    tier == :human_only
                }
              end

              def record_action(domain:, success:, **)
                consent_map.record_outcome(domain: domain, success: success)
                rate = consent_map.success_rate(domain: domain)
                total = consent_map.domains[domain][:total_actions]
                log.info "[consent] action recorded: domain=#{domain} success=#{success} rate=#{rate.round(2)} total=#{total}"

                {
                  domain:       domain,
                  success:      success,
                  success_rate: rate,
                  total:        total
                }
              end

              def evaluate_tier_change(domain:, **)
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

                result
              end

              def apply_tier_change(domain:, new_tier:, **)
                unless Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers.valid_tier?(tier: new_tier)
                  return { error: :invalid_tier, valid_tiers: Legion::Extensions::Agentic::Social::Consent::Helpers::Tiers::TIERS }
                end

                old_tier = consent_map.tier(domain: domain)
                consent_map.change_tier(domain: domain, tier: new_tier)
                changed = old_tier != new_tier
                log.info "[consent] tier applied: domain=#{domain} old=#{old_tier} new=#{new_tier} changed=#{changed}"
                { domain: domain, old_tier: old_tier, new_tier: new_tier, changed: changed }
              end

              def evaluate_all_tiers(**)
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

                { evaluated: evaluated, promotions: promotions, demotions: demotions }
              end

              def request_autonomous_approval(domain:, **)
                map = consent_map
                current_tier = map.tier(domain: domain)

                return { requested: false, error: 'already_autonomous' } if current_tier == :autonomous
                return { requested: false, error: 'already_pending' } if map.pending?(domain: domain)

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

                { requested: true, domain: domain, current_tier: current_tier, proposed_tier: :autonomous }
              end

              def approve_promotion(domain:, approved_by:, **)
                map = consent_map
                return { approved: false, error: 'no_pending_approval' } unless map.pending?(domain: domain)

                if map.pending_expired?(domain: domain)
                  map.clear_pending!(domain: domain)
                  return { approved: false, error: 'approval_expired' }
                end

                pending_tier = map.domains[domain][:pending_tier]
                old_tier = map.tier(domain: domain)
                map.clear_pending!(domain: domain)
                map.change_tier(domain: domain, tier: pending_tier)

                if defined?(Legion::Events)
                  Legion::Events.emit('consent.promotion_approved', {
                                        domain: domain, old_tier: old_tier, new_tier: pending_tier,
                                        approved_by: approved_by, at: Time.now.utc
                                      })
                end

                { approved: true, domain: domain, old_tier: old_tier, new_tier: pending_tier, approved_by: approved_by }
              end

              def reject_promotion(domain:, rejected_by:, reason: nil, **)
                map = consent_map
                return { rejected: false, error: 'no_pending_approval' } unless map.pending?(domain: domain)

                map.clear_pending!(domain: domain)

                if defined?(Legion::Events)
                  Legion::Events.emit('consent.promotion_rejected', {
                                        domain: domain, rejected_by: rejected_by, reason: reason, at: Time.now.utc
                                      })
                end

                { rejected: true, domain: domain, rejected_by: rejected_by, reason: reason }
              end

              def expire_pending_approvals(timeout: Legion::Extensions::Agentic::Social::Consent::Helpers::ConsentMap::APPROVAL_TIMEOUT, **)
                map = consent_map
                expired = 0

                map.domains.each_key do |domain|
                  next unless map.pending?(domain: domain)
                  next unless map.pending_expired?(domain: domain, timeout: timeout)

                  map.clear_pending!(domain: domain)
                  expired += 1
                end

                { expired: expired }
              end

              def evaluate_and_apply_tiers(**)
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

                { evaluated: candidates[:evaluated], applied_promotions: applied_promotions,
                  applied_demotions: applied_demotions, approval_requests: approval_requests,
                  expired_approvals: expired[:expired] }
              end

              def consent_status(domain: nil, **)
                if domain
                  entry = consent_map.domains[domain]
                  log.debug "[consent] status: domain=#{domain} tier=#{entry[:tier]} total=#{entry[:total_actions]}"
                  {
                    domain:       domain,
                    tier:         entry[:tier],
                    success_rate: consent_map.success_rate(domain: domain),
                    total:        entry[:total_actions],
                    eligible:     consent_map.eligible_for_change?(domain: domain)
                  }
                else
                  log.debug "[consent] status: domains=#{consent_map.domain_count}"
                  { domains: consent_map.to_h, count: consent_map.domain_count }
                end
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
