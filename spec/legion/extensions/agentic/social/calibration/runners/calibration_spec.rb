# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Calibration::Runners::Calibration do
  let(:client) { Legion::Extensions::Agentic::Social::Calibration::Client.new }

  describe '#update_calibration' do
    ['No worries, thanks!', 'Thanks! No worries.', "Perfect, don't change anything", "Don't change anything, perfect!"].each do |content|
      it "rewards praise without treating bare negation as correction: #{content}" do
        client.record_advisory_meta(advisory_id: 'praise', advisory_types: [:tone_adjustment])
        result = client.update_calibration(observation: { content: content })

        expect(result[:reaction_score]).to eq(0.675)
        expect(result[:deltas].first[:confidence]).to eq(0.25)
        expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.504375)
        expect(client.calibration_weights[:weights]).to eq(result[:weights])
      end
    end

    ['thanks, but that is wrong', 'wrong, but thanks'].each do |content|
      it "preserves explicit correction regardless of praise ordering: #{content}" do
        client.record_advisory_meta(advisory_id: 'correction', advisory_types: [:tone_adjustment])
        result = client.update_calibration(observation: { content: content, latency: 1, content_length: 100, direct_address: true })

        expect(result[:reaction_score]).to eq(0.325)
        expect(result[:deltas].first[:confidence]).to eq(1.0)
        expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.4825)
      end
    end
    it 'applies a negative implicit continuation signal to the calibration weight' do
      client.record_advisory_meta(advisory_id: 'implicit-negative', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see', continuation: false })

      expect(result[:reaction_score]).to eq(0.425)
      expect(result[:deltas].first[:confidence]).to eq(0.25)
      expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.498125)
    end

    it 'keeps an affirmative continuation signal positive' do
      client.record_advisory_meta(advisory_id: 'implicit-positive', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see', continuation: true })

      expect(result[:reaction_score]).to eq(0.575)
      expect(result[:deltas].first[:confidence]).to eq(0.25)
      expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.501875)
    end
    it 'keeps omitted continuation evidence neutral' do
      client.record_advisory_meta(advisory_id: 'implicit-neutral', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see' })

      expect(result[:reaction_score]).to eq(0.5)
      expect(result[:deltas].first[:confidence]).to eq(0.25)
      expect(result[:weights]['tone_adjustment']).to eq(0.5)
    end
    it 'lowers calibration for slow and short producer-shaped observations' do
      client.update_calibration(observation: { content: 'baseline', latency: 100, content_length: 100 })
      client.record_advisory_meta(advisory_id: 'implicit-negative-baseline', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see', latency: 200, content_length: 25 })

      expect(result[:reaction_score]).to eq(0.325)
      expect(result[:deltas].first[:confidence]).to eq(0.75)
      expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.486875)
    end

    it 'raises calibration for fast and long producer-shaped observations' do
      client.update_calibration(observation: { content: 'baseline', latency: 100, content_length: 100 })
      client.record_advisory_meta(advisory_id: 'implicit-positive-baseline', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see', latency: 50, content_length: 100 })

      expect(result[:reaction_score]).to eq(0.675)
      expect(result[:deltas].first[:confidence]).to eq(0.75)
      expect(result[:weights]['tone_adjustment']).to be_within(0.000001).of(0.513125)
    end

    it 'keeps producer-shaped baseline thresholds neutral' do
      client.update_calibration(observation: { content: 'baseline', latency: 100, content_length: 100 })
      client.record_advisory_meta(advisory_id: 'implicit-threshold', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'I see', latency: 150, content_length: 50 })

      expect(result[:reaction_score]).to eq(0.5)
      expect(result[:deltas].first[:confidence]).to eq(0.75)
      expect(result[:weights]['tone_adjustment']).to eq(0.5)
    end

    it 'skips when no observation' do
      result = client.update_calibration
      expect(result[:skipped]).to eq(:no_observation)
    end

    it 'skips when no advisory recorded' do
      result = client.update_calibration(observation: { content: 'hi', content_length: 2 })
      expect(result[:skipped]).to eq(:no_advisory)
    end

    it 'produces deltas when advisory recorded' do
      client.record_advisory_meta(advisory_id: 'test', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { advisory_id: 'test', content: 'thanks', direct_address: true, content_length: 20 })
      expect(result[:success]).to be true
      expect(result[:deltas]).not_to be_empty
    end

    it 'returns reaction_score in result when advisory recorded' do
      client.record_advisory_meta(advisory_id: 'test', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { advisory_id: 'test', content: 'thanks', direct_address: true, content_length: 20 })
      expect(result).to have_key(:reaction_score)
      expect(result[:reaction_score]).to be_a(Float)
    end

    it 'returns applied in result when advisory recorded with applied kwarg' do
      applied_data = { synapse_ids: [5, 6] }
      client.record_advisory_meta(advisory_id: 'test', advisory_types: [:tone_adjustment], applied: applied_data)
      result = client.update_calibration(observation: { advisory_id: 'test', content: 'thanks', direct_address: true, content_length: 20 })
      expect(result[:applied]).to eq(applied_data)
    end

    it 'keeps two humans baselines, pending exchanges and weights independent' do
      client.update_calibration(observation: { identity: 'alice', latency: 10 })
      client.update_calibration(observation: { identity: 'bob', latency: 1 })
      client.record_advisory_meta(advisory_id: 'alice-reply', advisory_types: [:tone_adjustment],
                                  applied: { identity: 'alice', exchange_id: 'a' })
      client.record_advisory_meta(advisory_id: 'bob-reply', advisory_types: [:verbosity_adjustment],
                                  applied: { identity: 'bob', exchange_id: 'b' })

      wrong_human = client.update_calibration(observation: { identity: 'bob', exchange_id: 'a', content: 'wrong' })
      expect(wrong_human[:skipped]).to eq(:no_advisory)
      bob = client.update_calibration(observation: { identity: 'bob', exchange_id: 'b', content: 'wrong' })
      alice = client.update_calibration(observation: { identity: 'alice', exchange_id: 'a', latency: 7.9 })

      expect(bob[:weights]['verbosity_adjustment']).to be < 0.5
      expect(bob[:weights]['tone_adjustment']).to eq(0.5)
      expect(alice[:reaction_score]).to eq(0.6)
      expect(alice[:weights]['tone_adjustment']).to be > 0.5
      expect(alice[:weights]['verbosity_adjustment']).to eq(0.5)
      expect(client.calibration_weights[:weights].values).to all(eq(0.5))
    end

    it 'does not consume scoped feedback using missing or contradictory identity' do
      client.record_advisory_meta(advisory_id: 'alice', advisory_types: [:tone_adjustment],
                                  applied: { identity: 'alice', exchange_id: 'a' })
      expect(client.update_calibration(observation: { exchange_id: 'a', content: 'wrong' })[:skipped]).to eq(:no_advisory)
      result = client.update_calibration(identity: 'alice', observation: { identity: 'bob', exchange_id: 'a', content: 'wrong' })
      expect(result[:skipped]).to eq(:identity_mismatch)
      expect(client.calibration_weights(identity: 'alice')[:weights]['tone_adjustment']).to eq(0.5)
      result = client.update_calibration(observation: { identity: 'alice', exchange_id: 'a', content: 'thanks' })
      expect(result[:weights]['tone_adjustment']).to be > 0.5
    end

    it 'uses an injected registry as the state owner across client instances' do
      registry = Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationRegistry.new
      writer = Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)
      reader = Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)
      writer.record_advisory_meta(advisory_id: 'shared', identity: 'alice', advisory_types: [:tone_adjustment])
      reader.update_calibration(observation: { identity: 'alice', content: 'wrong' })

      expect(writer.calibration_weights(identity: 'alice')[:weights]['tone_adjustment']).to be < 0.5
      expect(reader.calibration_stats(identity: 'alice')[:history_counts]['tone_adjustment']).to eq(1)
      expect(client.calibration_weights(identity: 'alice')[:weights]['tone_adjustment']).to eq(0.5)
    end

    it 'keeps a bare runner on the same scoped contract as clients' do
      runner = Object.new.extend(described_class)
      runner.record_advisory_meta(advisory_id: 'bare', identity: 'alice', advisory_types: [:tone_adjustment])
      runner.update_calibration(observation: { identity: 'bob', content: 'wrong' })
      runner.update_calibration(observation: { identity: 'alice', content: 'thanks' })

      expect(runner.calibration_weights(identity: 'alice')[:weights]['tone_adjustment']).to be > 0.5
      expect(runner.calibration_weights(identity: 'bob')[:weights]['tone_adjustment']).to eq(0.5)
    end
  end

  describe '#record_advisory_meta' do
    it 'succeeds' do
      result = client.record_advisory_meta(advisory_id: 'abc', advisory_types: [:partner_hint])
      expect(result[:success]).to be true
    end

    it 'accepts and passes applied kwarg' do
      applied_data = { synapse_ids: [1, 2], strategy: 'verbosity' }
      result = client.record_advisory_meta(advisory_id: 'abc', advisory_types: [:partner_hint], applied: applied_data)
      expect(result[:success]).to be true
      # Verify the applied data flows through to evaluate_reaction
      eval_result = client.update_calibration(observation: { advisory_id: 'abc', content: 'thanks', content_length: 10 })
      expect(eval_result[:applied]).to eq(applied_data)
    end
  end

  describe '#detect_explicit_feedback' do
    it 'returns positive for thanks' do
      result = client.detect_explicit_feedback(content: 'thanks!')
      expect(result[:feedback]).to eq(:positive)
    end

    it 'returns negative for wrong' do
      result = client.detect_explicit_feedback(content: 'wrong answer')
      expect(result[:feedback]).to eq(:negative)
    end

    it 'returns neutral for ambiguous' do
      result = client.detect_explicit_feedback(content: 'okay')
      expect(result[:feedback]).to eq(:neutral)
    end
  end

  describe '#calibration_weights' do
    it 'returns all advisory types' do
      result = client.calibration_weights
      expect(result[:weights].keys.size).to eq(5)
    end
  end

  describe '#calibration_stats' do
    it 'returns stats hash' do
      result = client.calibration_stats
      expect(result[:success]).to be true
      expect(result).to have_key(:weights)
      expect(result).to have_key(:history_counts)
      expect(result).to have_key(:dirty)
    end
  end

  describe 'owner-scoped feedback' do
    let(:scope) { { agent_id: 'one', identity: 'reader' } }
    let(:receipt) { scope.merge(delivery_status: :returned, adjustment_ids: ['tone']) }

    it 'keeps the same person independent across agents and other people independent on the same agent' do
      client.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-1', advisory_types: [:tone_adjustment], applied: receipt)
      response = { advisory_id: 'receipt-1', content: 'Perfect.' }
      expect(client.update_calibration(agent_id: 'two', identity: 'reader', observation: response)).to include(skipped: :no_advisory)
      expect(client.update_calibration(agent_id: 'one', identity: 'other', observation: response)).to include(skipped: :no_advisory)
      result = client.update_calibration(agent_id: 'one', identity: 'reader', observation: response)
      expect(result[:weights]['tone_adjustment']).to be > 0.5
      expect(client.calibration_stats(agent_id: 'one', identity: 'reader')[:history_counts]).to eq('tone_adjustment' => 1)
      expect(client.calibration_weights(agent_id: 'two', identity: 'reader')[:weights].values).to all(eq(0.5))
      expect(client.calibration_weights(agent_id: 'one', identity: 'other')[:weights].values).to all(eq(0.5))
      expect(client.calibration_weights[:weights].values).to all(eq(0.5))
    end

    it 'requires a trusted caller scope rather than borrowing identity from a payload' do
      expect(client.record_advisory_meta(advisory_id: 'receipt-1', advisory_types: [:tone_adjustment],
                                         applied: receipt)).to include(success: false, error: :identity_mismatch)
      expect(client.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-1', advisory_types: [:tone_adjustment],
                                         applied: receipt)).to include(success: true)
      observation = { advisory_id: 'receipt-1', content: 'Wrong.', identity: 'other' }
      expect(client.update_calibration(agent_id: 'one', identity: 'reader', observation: observation)).to include(skipped: :identity_mismatch)
      expect(client.update_calibration(observation: observation.merge(scope))).to include(skipped: :identity_mismatch)
      expect(client.update_calibration(agent_id: 'one', identity: 'reader', observation: observation.merge(scope))).to include(feedback: :negative)
    end

    it 'never downgrades a partial or owner-scoped application to legacy scoring' do
      incomplete = { adjustment_ids: ['tone'] }
      expect(client.record_advisory_meta(identity: 'reader', advisory_id: 'incomplete', advisory_types: [:tone_adjustment],
                                         applied: incomplete)).to include(success: false)
      expect(client.record_advisory_meta(identity: 'reader', agent_id: 'one', advisory_id: 'empty',
                                         advisory_types: [:tone_adjustment])).to include(success: false)
      applied = incomplete.merge(delivery_status: :sent)
      expect(client.record_advisory_meta(identity: 'reader', advisory_id: 'sent', advisory_types: [:tone_adjustment],
                                         applied: applied)).to include(success: true)

      reaction = { identity: 'reader', advisory_id: 'sent', content: 'Perfect!' }
      expect(client.update_calibration(observation: reaction)).to include(skipped: :no_advisory)
      expect(client.update_calibration(identity: 'reader', observation: reaction.except(:advisory_id))).to include(skipped: :no_advisory)
      weak = reaction.merge(content: 'I see', continuation: true, latency: 1, content_length: 100)
      expect(client.update_calibration(identity: 'reader', observation: weak)).to include(skipped: :neutral_feedback)
      expect(client.calibration_stats(identity: 'reader')[:history_counts]).to be_empty
      expect(client.update_calibration(identity: 'reader', observation: reaction)).to include(feedback: :positive)
    end

    it 'does not grade or consume an older advisory on a nonhuman turn' do
      client.record_advisory_meta(advisory_id: 'legacy', advisory_types: [:tone_adjustment])
      reply = { content: 'Perfect!', continuation: true, role: :tool }
      expect(client.update_calibration(observation: reply)).to include(skipped: :neutral_feedback)
      expect(client.calibration_stats[:history_counts]).to be_empty
      expect(client.update_calibration(observation: { content: 'wrong' })[:reaction_score]).to eq(0.325)
    end

    it 'handles simultaneous pending replies without a latest-message fallback' do
      client.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-1', advisory_types: [:tone_adjustment], applied: receipt)
      client.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-2', advisory_types: [:format_adjustment], applied: receipt)
      expect(client.update_calibration(agent_id: 'one', identity: 'reader', observation: { content: 'Perfect.' })).to include(skipped: :no_advisory)
      client.update_calibration(agent_id: 'one', identity: 'reader', observation: { advisory_id: 'receipt-2', content: 'Wrong.' })
      result = client.update_calibration(agent_id: 'one', identity: 'reader', observation: { advisory_id: 'receipt-1', content: 'Perfect.' })
      expect(result[:weights]['tone_adjustment']).to be > 0.5
      expect(result[:weights]['format_adjustment']).to be < 0.5
    end

    it 'supports an explicitly shared registry and a bare runner' do
      registry = Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationRegistry.new
      writer = Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)
      reader = Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)
      writer.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-1', advisory_types: [:tone_adjustment], applied: receipt)
      observation = { advisory_id: 'receipt-1', content: 'Perfect.' }
      expect(reader.update_calibration(agent_id: 'one', identity: 'reader', observation: observation)).to include(feedback: :positive)
      expect(writer.calibration_stats(agent_id: 'one', identity: 'reader')[:history_counts]).to eq('tone_adjustment' => 1)
      runner = Object.new.extend(described_class)
      expect(runner.update_calibration(agent_id: 'one', identity: 'reader', observation: observation)).to include(skipped: :no_advisory)
      runner.record_advisory_meta(agent_id: 'one', identity: 'reader', advisory_id: 'receipt-1', advisory_types: [:tone_adjustment], applied: receipt)
      expect(runner.update_calibration(agent_id: 'one', identity: 'reader', observation: observation)).to include(feedback: :positive)
    end
  end

  describe 'private relationship data' do
    it 'never reads, extracts, embeds, or publishes partner data on automatic sync or direct legacy calls' do
      local = double('apollo local', started?: true)
      stub_const('Legion::Apollo::Local', local)
      stub_const('Legion::LLM', double('llm', started?: true))
      stub_const('Legion::Extensions::Agentic::Memory::Trace::Runners::Traces', Module.new)
      expect(local).not_to receive(:query_by_tags)
      expect(local).not_to receive(:upsert)
      expect(local).not_to receive(:promote_to_global)
      expect(Legion::LLM).not_to receive(:chat)
      expect(Legion::LLM).not_to receive(:embed)

      expect(client.extract_preferences_via_llm).to include(skipped: :private_partner_data, preferences_extracted: 0)
      expect(client.promote_partner_knowledge).to include(skipped: :private_partner_data, promoted: 0)
      expect(client.sync_partner_knowledge).to include(status: :skipped, skipped: :private_partner_data)
      scoped = client.sync_partner_knowledge(identity: 'owner', agent_id: 'one')
      expect(scoped[:results][:preferences]).to include(skipped: :private_partner_data)
      expect(scoped[:results][:promotion]).to include(promoted: 0)
    end
  end
end
