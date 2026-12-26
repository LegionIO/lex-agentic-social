# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'
require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        module Calibration
          extend Legion::Logging::Helper

          # Classify only a short, direct human reply. A match describes the
          # reply's intent. Ownership, correlation and permission are separate.
          module Feedback
            POSITIVE = [
              /\A(?:no worries[,! ]+thanks|thanks[,! ]+no worries)\z/,
              /\A(?:perfect[,! ]+don't change anything|don't change anything[,! ]+perfect)\z/,
              /\A(?:thanks|thank you)(?: (?:so much|for (?:this|that|your help)))?\z/,
              /\A (?:(?:yes|thanks|thank\ you)[,\ ]+)?
                   (?:perfect|exactly|great|nice|good|(?<usefulness>helpful)|correct|spot\ on)
                   (?:\ (?:answer|work|job|response|thanks|right|what\ i\ (?:needed|wanted|asked\ for)))? \z/x,
              /\A (?:that|this|it)(?:'s|\ is|\ was)\ (?:very\ |really\ )?
                   (?:(?<usefulness>helpful)|great|good|perfect|correct|right|exactly\ what\ i\ (?:needed|wanted|asked\ for)) \z/x,
              /\A(?:that worked|you got it right|you nailed it|i like (?:this|that)(?: answer| response)?|👍)\z/
            ].freeze
            NEGATIVE = [
              /\A (?:(?:no|thanks,?\ but)[,\ ]+)? (?:(?:this|that|it)(?:'s|\ is|\ was)\ )?
                   (?:wrong|incorrect|(?<usefulness>unhelpful|not\ helpful)|not\ (?:right|correct))
                   (?:\ (?:answer|response))?(?:,?\ stop)? \z/x,
              /\A(?:no[, ]+)?(?:(?:this|that)(?:'s| is| was) )?not what i (?:asked for|wanted|needed)\z/,
              /\A(?:i )?(?:didn't|did not) ask for (?:this|that)\z/,
              /\A(?:wrong|incorrect)(?: answer)?,? but thanks\z/,
              /\A(?:bad answer|(?<usefulness>that didn't help)|i dislike this answer|👎)\z/
            ].freeze
            CORRECTION = [
              /\A (?:no|actually|instead|correction)[,:]\ *(?:please\ )?
                   (?:use|give\ me|show|start\ with|lead\ with|keep|make|focus\ on|check|include|skip|prefer|
                    prioritize|try|i\ (?:want|prefer|meant|asked\ for))\ .+ \z/x,
              /\A(?:no[, ]+)?i meant .+\z/,
              /\A(?:i (?:wanted|asked for)|(?:this|that) should (?:have been|be)) .+ (?:not|instead of|rather than) .+\z/,
              /\A(?:no[, ]+)?(?:shorter|longer|more detail|less detail)(?:,? please)?\z/,
              /\A(?:please )?(?:use|show|lead with|give me|try|check|prioritize) .+ instead\z/
            ].freeze
            private_constant :POSITIVE, :NEGATIVE, :CORRECTION

            module_function

            def direct_turn?(source_type: :human_direct, content_type: :text, role: :user, **metadata)
              source_type.to_s == 'human_direct' && %w[user human].include?(role.to_s) &&
                %w[text text/plain input_text].include?(content_type.to_s) && !indirect?(metadata: metadata)
            end

            def classify(content:, **metadata, &)
              return :neutral unless direct_turn?(**metadata)

              policy = Legion::Extensions::Agentic::Social.settings[:calibration]
              Legion::Extensions::Agentic::Social::Helpers::SettingsValidation.calibration!(policy: policy)
              return :neutral unless valid_text?(content: content, limit: policy[:max_feedback_bytes])

              text = normalize(content: content)
              return :neutral if text.match?(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}"“”‘<>~\[\]{}\x23$*|\x60?]|(?<![a-z])'|'(?![a-z])/)

              return :neutral if policy[:ignored_phrases].any? { |phrase| normalize(content: phrase) == text }

              return :negative if judgment?(patterns: NEGATIVE, text:, &)
              return :positive if judgment?(patterns: POSITIVE, text:, &)
              return :correction if CORRECTION.any? { |pattern| pattern.match?(text) }

              :neutral
            end

            # A general acknowledgment and a usefulness judgment may have
            # the same polarity. Report only the scope of the matched branch.
            def judgment?(patterns:, text:, **)
              patterns.any? do |pattern|
                match = pattern.match(text)
                next false unless match

                yield :usefulness if block_given? && match.named_captures['usefulness']
                true
              end
            end

            def indirect?(metadata:, **)
              %i[quoted replay replayed tool_call_id tool_result document].any? { |key| metadata[key] } ||
                %w[assistant tool tool_result document system].include?(metadata[:source].to_s)
            end

            def normalize(content:, **)
              content.strip.downcase.tr('’', "'").squeeze(' ').sub(/[.!]+\z/, '')
            end

            def valid_text?(content:, limit:, **)
              content.is_a?(String) && content.bytesize <= limit && content.valid_encoding? &&
                [Encoding::UTF_8, Encoding::US_ASCII].include?(content.encoding)
            end
            private_class_method :judgment?, :indirect?, :normalize, :valid_text?
          end

          def self.feedback(content: nil, source_type: :human_direct, content_type: :text, **metadata, &)
            started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
            log.debug("Feedback classification text=#{content.is_a?(String)}")
            decision = Legion::Extensions::Agentic::Social::Calibration::Feedback.classify(
              content: content, source_type: source_type, content_type: content_type, **metadata, &
            )
            elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
            log.info("Feedback classified decision=#{decision} duration_ms=#{elapsed_ms.round(3)}")
            decision
          end
        end
      end
    end
  end
end
