# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Symbiosis
          module Runners
            module CognitiveSymbiosis
              include Legion::Logging::Helper
              extend self

              include Legion::Extensions::Helpers::Lex if defined?(Legion::Extensions::Helpers::Lex)

              def create_bond(subsystem_a:, subsystem_b:, relationship_type:, strength: nil, benefit_ratio: nil, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                result = eng.create_bond(
                  subsystem_a:       subsystem_a,
                  subsystem_b:       subsystem_b,
                  relationship_type: relationship_type.to_sym,
                  strength:          strength,
                  benefit_ratio:     benefit_ratio
                )
                msg = if result[:created]
                        "[symbiosis] bond created: #{subsystem_a}<->#{subsystem_b} type=#{relationship_type}"
                      else
                        "[symbiosis] bond skipped: #{result[:reason]}"
                      end
                log.debug msg
                reply = { success: result[:created], **result }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[symbiosis] action=#{__method__} reason=#{reply[:reason]}") unless reply[:success]
                log.info("[symbiosis] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              def activate(subsystem_a:, subsystem_b:, amount: 0.05, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                result = eng.activate_interaction(
                  subsystem_a: subsystem_a,
                  subsystem_b: subsystem_b,
                  amount:      amount.clamp(0.0, 1.0)
                )
                found = result.fetch(:found, false)
                log.debug "[symbiosis] activate #{subsystem_a}<->#{subsystem_b} found=#{found}"
                reply = { success: found, **result }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[symbiosis] action=#{__method__} reason=not_found") unless found
                log.info("[symbiosis] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              def health_status(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                health = eng.measure_ecosystem_health
                log.debug "[symbiosis] health score=#{health[:score]} label=#{health[:label]}"
                reply = { success: true, **health }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[symbiosis] action=#{__method__} health=#{health[:label]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              def list_bonds(subsystem_id: nil, relationship_type: nil, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                bonds = if subsystem_id
                          eng.ecosystem.symbiotic_web(subsystem_id).map(&:to_h)
                        else
                          eng.ecosystem.all_bonds.map(&:to_h)
                        end

                bonds = bonds.select { |b| b[:relationship_type] == relationship_type.to_sym } if relationship_type
                log.debug "[symbiosis] list_bonds count=#{bonds.size}"
                reply = { success: true, bonds: bonds, count: bonds.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[symbiosis] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              def detect_parasites(strength_threshold: 0.0, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                parasites = eng.detect_parasites(strength_threshold: strength_threshold.clamp(0.0, 1.0))
                log.debug "[symbiosis] detect_parasites count=#{parasites.size}"
                reply = { success: true, parasites: parasites, count: parasites.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[symbiosis] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              def ecosystem_report(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || default_engine
                report = eng.ecosystem_report
                log.debug "[symbiosis] ecosystem_report health=#{report.dig(:health, :label)}"
                reply = { success: true, **report }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[symbiosis] action=#{__method__} health=#{report.dig(:health, :label)} duration_ms=#{elapsed_ms.round(3)}")
                reply
              rescue ArgumentError => e
                handle_exception(e, level: :warn, operation: __method__)
                { success: false, error: e.message }
              end

              private

              def default_engine
                @default_engine ||= Legion::Extensions::Agentic::Social::Symbiosis::Helpers::SymbiosisEngine.new
              end
            end
          end
        end
      end
    end
  end
end
