# frozen_string_literal: true

require 'legion/extensions/agentic/social/attachment/subject'
require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Social
        # A short-lived projection from one host-validated relationship snapshot.
        # Human choices and verified task checks measure different things.
        class TaskEvidence
          extend Legion::Logging::Helper

          RECEIPT = /\A[0-9a-f]{64}(?:\.\d+)?\z/
          LABEL = /\A[a-z][a-z0-9_.-]{0,63}\z/
          CHOICE = %i[id task source action outcome].freeze
          PAIR = %i[id task source winner loser].freeze
          CHECK = %i[id task source method focus success at].freeze
          OUTCOMES = %w[accepted rejected].freeze
          FLAGS = [true, false].freeze
          private_constant :RECEIPT, :LABEL, :CHOICE, :PAIR, :CHECK, :OUTCOMES, :FLAGS

          def initialize(subject:, snapshot:, context_key:, generation:, task:, choices:, outcomes:, **)
            started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond)
            raise ArgumentError, 'attachment subject required' unless subject.is_a?(Legion::Extensions::Agentic::Social::Attachment::Subject)

            model = subject.restore(snapshot: snapshot)
            raise ArgumentError, 'unmatched attachment' unless model

            @subject = subject
            @context_key = context_key.dup.freeze
            @generation = generation.dup.freeze
            @event_id = snapshot.fetch(:last_event).dup.freeze
            decisions = self.class.choices(task: task, records: choices)
            checks = self.class.checks(task: task, records: outcomes)
            @summary = {
              contact_count: model.interaction_count, choice_count: decisions.size, check_count: checks.size,
              accepted: decisions.count { |row| row[:outcome] == 'accepted' },
              rejected: decisions.count { |row| row[:outcome] == 'rejected' },
              comparisons: decisions.count { |row| row.key?(:winner) },
              passed: checks.count { |row| row[:success] }
            }.freeze
            elapsed_ms = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :float_millisecond) - started
            self.class.log.info("Task evidence choices=#{decisions.size} checks=#{checks.size} duration_ms=#{elapsed_ms.round(3)}")
            freeze
          end

          def inspect
            "#<#{self.class.name}>"
          end

          def summary(agent_id:, identity:, context_key:, generation:, event_id:, **)
            unless @subject.matches?(agent_id: agent_id, identity: identity) &&
                   context_key == @context_key && generation == @generation && event_id == @event_id
              self.class.log.warn('Task evidence rejected reason=scope_mismatch')
              return
            end

            @summary
          end

          # Filter the task before applying the caller's evidence window. A
          # duplicate cannot take a second slot or overrule a conflicting copy.
          def self.choices(task:, records:, **)
            choices = unique(task: task, records: records).select do |row|
              next false unless row[:source] == 'human'

              if row.key?(:action)
                (row.keys - CHOICE).empty? && label?(value: row[:action]) && OUTCOMES.include?(row[:outcome])
              else
                (row.keys - PAIR).empty? && label?(value: row[:winner]) && label?(value: row[:loser]) && row[:winner] != row[:loser]
              end
            end
            log.debug("Task evidence human choices=#{choices.size}")
            choices
          end

          def self.checks(task:, records:, **)
            checks = unique(task: task, records: records).select do |row|
              (row.keys - CHECK).empty? && row[:source] == 'verified' && FLAGS.include?(row[:success]) &&
                label?(value: row[:focus]) && label?(value: row[:method]) &&
                Legion::Extensions::Agentic::Social::Attachment::Subject.digest?(value: row[:id])
            end
            log.debug("Task evidence verified checks=#{checks.size}")
            checks
          end

          def self.unique(task:, records:, **)
            return [] unless records.is_a?(Array) && label?(value: task)

            matches = records.select do |row|
              row.is_a?(Hash) && row[:task] == task && row[:id].is_a?(String) && row[:id].ascii_only? && RECEIPT.match?(row[:id])
            end
            matches.group_by { |row| row[:id] }.values.filter_map { |rows| rows.first if rows.uniq.one? }
          end

          def self.label?(value:, **)
            value.is_a?(String) && value.ascii_only? && LABEL.match?(value)
          end

          private_class_method :unique, :label?
        end
      end
    end
  end
end
