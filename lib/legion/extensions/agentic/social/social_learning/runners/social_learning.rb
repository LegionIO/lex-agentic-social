# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module SocialLearning
          module Runners
            module SocialLearning
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def register_model_agent(agent_id:, domain:, prestige: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                init_prestige = prestige || Legion::Extensions::Agentic::Social::SocialLearning::Helpers::Constants::DEFAULT_PRESTIGE
                log.debug "[social_learning] register_model agent=#{agent_id} domain=#{domain} prestige=#{init_prestige}"
                model = engine.register_model(agent_id: agent_id, domain: domain, prestige: init_prestige)
                reply = { success: true, model: model.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} registered=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def observe_agent_behavior(model_id:, action:, domain:, outcome:, context: {}, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] observe model=#{model_id} action=#{action} domain=#{domain} outcome=#{outcome}"
                behavior = engine.observe_behavior(
                  model_id: model_id,
                  action:   action,
                  domain:   domain,
                  outcome:  outcome,
                  context:  context
                )
                reply = if behavior
                          { success: true, behavior: behavior.to_h }
                        else
                          { success: false, reason: 'model not found or below attention threshold' }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[social_learning] action=#{__method__} reason=model_unavailable_or_below_threshold") unless behavior
                log.info("[social_learning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def retained_behaviors(domain: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] retained_behaviors domain=#{domain.inspect}"
                behaviors = engine.retained_behaviors(domain: domain)
                reply = { success: true, behaviors: behaviors.map(&:to_h), count: behaviors.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reproducible_behaviors(domain: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] reproducible_behaviors domain=#{domain.inspect}"
                behaviors = engine.reproducible_behaviors(domain: domain)
                reply = { success: true, behaviors: behaviors.map(&:to_h), count: behaviors.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reproduce_observed_behavior(behavior_id:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] reproduce behavior_id=#{behavior_id}"
                behavior = engine.reproduce_behavior(behavior_id: behavior_id)
                reply = if behavior
                          { success: true, behavior: behavior.to_h }
                        else
                          { success: false, reason: 'behavior not found or retention too low' }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[social_learning] action=#{__method__} reason=behavior_unavailable_or_low_retention") unless behavior
                log.info("[social_learning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def reinforce_reproduction(behavior_id:, outcome:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] reinforce behavior_id=#{behavior_id} outcome=#{outcome}"
                result = engine.reinforce_reproduction(behavior_id: behavior_id, outcome: outcome)
                reply = if result
                          { success: true }.merge(result)
                        else
                          { success: false, reason: 'behavior or model not found' }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[social_learning] action=#{__method__} reason=behavior_or_model_not_found") unless result
                log.info("[social_learning] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def best_model_agents(limit: 5, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                lim = limit.to_i
                log.debug "[social_learning] best_model_agents limit=#{lim}"
                models = engine.best_models(limit: lim)
                reply = { success: true, models: models.map(&:to_h), count: models.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def domain_models(domain:, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug "[social_learning] domain_models domain=#{domain}"
                models = engine.by_domain(domain: domain)
                reply = { success: true, models: models.map(&:to_h), count: models.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def update_social_learning(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[social_learning] update_social_learning decay+prune cycle'
                engine.decay_all
                engine.prune_forgotten
                stats = engine.to_h
                reply = { success: true }.merge(stats)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} models=#{stats[:model_count]} retained=#{stats[:retained_count]} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def social_learning_stats(**)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug '[social_learning] social_learning_stats'
                reply = { success: true }.merge(engine.to_h)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[social_learning] action=#{__method__} models=#{reply[:model_count]} behaviors=#{reply[:behavior_count]} " \
                         "duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def engine
                @engine ||= Legion::Extensions::Agentic::Social::SocialLearning::Helpers::SocialLearningEngine.new
              end
            end
          end
        end
      end
    end
  end
end
