# frozen_string_literal: true

require 'legion/logging'
require 'securerandom'

module Legion
  module Extensions
    module Agentic
      module Social
        module PerspectiveShifting
          module Runners
            module PerspectiveShifting
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              # --- Perspective management ---

              def add_perspective(name:, type: :stakeholder, priorities: [], empathy: Legion::Extensions::Agentic::Social::PerspectiveShifting::Helpers::Constants::DEFAULT_EMPATHY,
                                  bias: nil, expertise_domains: [], engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[perspective_shifting] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng    = engine || shifting_engine
                result = eng.add_perspective(name: name, type: type, priorities: priorities,
                                             empathy: empathy, bias: bias, expertise_domains: expertise_domains)
                if result.is_a?(Hash) && result[:error]
                  log.warn("[perspective_shifting] action=#{__method__} reason=#{result[:error]}")
                  return { success: false, error: result[:error] }
                end

                log.debug "[perspective_shifting] added perspective name=#{name} type=#{type} id=#{result.id[0..7]}"
                reply = { success: true, perspective: result.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} result=created duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def list_perspectives(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng   = engine || shifting_engine
                persp = eng.perspectives.values.map(&:to_h)
                log.debug "[perspective_shifting] list_perspectives count=#{persp.size}"
                reply = { success: true, perspectives: persp, count: persp.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def get_perspective(perspective_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng   = engine || shifting_engine
                persp = eng.perspectives[perspective_id]
                reply = if persp
                          { success: true, found: true, perspective: persp.to_h }
                        else
                          log.debug "[perspective_shifting] perspective not found id=#{perspective_id[0..7]}"
                          { success: false, found: false }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.warn("[perspective_shifting] action=#{__method__} reason=not_found") unless persp
                log.info("[perspective_shifting] action=#{__method__} success=#{reply[:success]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # --- Situation management ---

              def add_situation(content:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[perspective_shifting] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng    = engine || shifting_engine
                result = eng.add_situation(content: content)
                if result.is_a?(Hash) && result[:error]
                  log.warn("[perspective_shifting] action=#{__method__} reason=#{result[:error]}")
                  return { success: false, error: result[:error] }
                end

                log.debug "[perspective_shifting] added situation id=#{result[:id][0..7]}"
                reply = { success: true, situation_id: result[:id], content: result[:content] }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} result=created duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def list_situations(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng  = engine || shifting_engine
                sits = eng.situations.values.map { |s| s.merge(views: s[:views].map(&:to_h)) }
                log.debug "[perspective_shifting] list_situations count=#{sits.size}"
                reply = { success: true, situations: sits, count: sits.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # --- View generation and retrieval ---

              def generate_view(situation_id:, perspective_id:, valence: 0.0,
                                concerns: [], opportunities: [], confidence: 0.5, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[perspective_shifting] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng    = engine || shifting_engine
                result = eng.generate_view(
                  situation_id:   situation_id,
                  perspective_id: perspective_id,
                  valence:        valence,
                  concerns:       concerns,
                  opportunities:  opportunities,
                  confidence:     confidence
                )
                if result.is_a?(Hash) && result[:error]
                  log.warn("[perspective_shifting] action=#{__method__} reason=#{result[:error]}")
                  return { success: false, error: result[:error] }
                end

                log.debug "[perspective_shifting] generated view id=#{result.id[0..7]} " \
                          "valence=#{result.valence.round(2)}"
                reply = { success: true, view: result.to_h }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} generated=true duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def views_for_situation(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng   = engine || shifting_engine
                views = eng.views_for_situation(situation_id: situation_id)
                log.debug "[perspective_shifting] views_for_situation id=#{situation_id[0..7]} count=#{views.size}"
                reply = { success: true, views: views.map(&:to_h), count: views.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              # --- Analysis ---

              def perspective_agreement(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng       = engine || shifting_engine
                score     = eng.perspective_agreement(situation_id: situation_id)
                label     = Legion::Extensions::Agentic::Social::PerspectiveShifting::Helpers::Constants.agreement_label(score)
                log.debug "[perspective_shifting] agreement situation=#{situation_id[0..7]} score=#{score.round(2)} label=#{label}"
                reply = { success: true, situation_id: situation_id, agreement: score, label: label }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} label=#{label} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def blind_spots(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng   = engine || shifting_engine
                spots = eng.blind_spots(situation_id: situation_id)
                log.debug "[perspective_shifting] blind_spots situation=#{situation_id[0..7]} count=#{spots.size}"
                reply = { success: true, situation_id: situation_id, blind_spots: spots, count: spots.size }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} count=#{reply[:count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def coverage_score(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng   = engine || shifting_engine
                score = eng.coverage_score(situation_id: situation_id)
                label = Legion::Extensions::Agentic::Social::PerspectiveShifting::Helpers::Constants.coverage_label(score)
                log.debug "[perspective_shifting] coverage situation=#{situation_id[0..7]} score=#{score.round(2)} label=#{label}"
                reply = { success: true, situation_id: situation_id, coverage: score, label: label }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} label=#{label} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def dominant_view(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng  = engine || shifting_engine
                view = eng.dominant_view(situation_id: situation_id)
                reply = if view
                          log.debug "[perspective_shifting] dominant_view situation=#{situation_id[0..7]} confidence=#{view.confidence.round(2)}"
                          { success: true, found: true, view: view.to_h }
                        else
                          { success: true, found: false }
                        end
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} found=#{reply[:found]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def synthesize(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[perspective_shifting] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng    = engine || shifting_engine
                result = eng.synthesize(situation_id: situation_id)
                if result[:error]
                  log.warn("[perspective_shifting] action=#{__method__} reason=#{result[:error]}")
                  return { success: false, error: result[:error] }
                end

                log.info "[perspective_shifting] synthesized situation=#{situation_id[0..7]} " \
                         "valence=#{result[:weighted_valence].round(2)} views=#{result[:view_count]}"
                reply = result.merge(success: true)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} views=#{result[:view_count]} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def most_divergent_pair(situation_id:, engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                log.debug("[perspective_shifting] action=#{__method__} custom_engine=#{!engine.nil?}")
                eng  = engine || shifting_engine
                pair = eng.most_divergent_pair(situation_id: situation_id)
                unless pair
                  log.debug '[perspective_shifting] most_divergent_pair: not enough views'
                  elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                  log.info("[perspective_shifting] action=#{__method__} found=false duration_ms=#{elapsed_ms.round(3)}")
                  return { success: true, found: false }
                end

                divergence = (pair[0].valence - pair[1].valence).abs.round(10)
                log.debug "[perspective_shifting] most_divergent_pair divergence=#{divergence.round(2)}"
                reply = { success: true, found: true, views: pair.map(&:to_h), divergence: divergence }
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} divergence=#{divergence} duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              def engine_status(engine: nil, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
                eng = engine || shifting_engine
                log.debug '[perspective_shifting] engine_status'
                reply = { success: true }.merge(eng.to_h)
                elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
                log.info("[perspective_shifting] action=#{__method__} result=reported duration_ms=#{elapsed_ms.round(3)}")
                reply
              end

              private

              def shifting_engine
                @shifting_engine ||= Legion::Extensions::Agentic::Social::PerspectiveShifting::Helpers::ShiftingEngine.new
              end
            end
          end
        end
      end
    end
  end
end
