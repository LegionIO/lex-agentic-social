# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/calibration/client'

RSpec.describe Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore do
  subject(:store) { described_class.new }

  describe '#initialize' do
    it 'starts with neutral weights for all advisory types' do
      expect(store.weights.size).to eq(5)
      store.weights.each_value { |v| expect(v).to eq(0.5) }
    end

    it 'starts clean' do
      expect(store).not_to be_dirty
    end

    it 'starts with empty history' do
      expect(store.history).to be_empty
    end
  end

  describe '#dirty? and #mark_clean!' do
    it 'becomes dirty after evaluation' do
      store.record_advisory(advisory_id: 'test', advisory_types: [:tone_adjustment])
      store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks', direct_address: true, content_length: 50 })
      expect(store).to be_dirty
    end

    it 'returns self from mark_clean!' do
      expect(store.mark_clean!).to eq(store)
    end

    it 'is clean after mark_clean!' do
      store.record_advisory(advisory_id: 'test', advisory_types: [:tone_adjustment])
      store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
      store.mark_clean!
      expect(store).not_to be_dirty
    end
  end

  describe '#record_advisory' do
    it 'stores advisory metadata for next evaluation' do
      store.record_advisory(advisory_id: 'abc', advisory_types: %i[tone_adjustment verbosity_adjustment])
      result = store.evaluate_reaction(observation: { advisory_id: 'abc', content: 'thanks' })
      expect(result).not_to be_nil
      expect(result[:deltas].size).to eq(2)
    end

    it 'stores applied kwarg when provided' do
      applied_data = { synapse_ids: [1, 2, 3], strategy: 'tone' }
      store.record_advisory(advisory_id: 'abc', advisory_types: [:tone_adjustment], applied: applied_data)
      result = store.evaluate_reaction(observation: { advisory_id: 'abc', content: 'thanks' })
      expect(result[:applied]).to eq(applied_data)
    end

    it 'stores nil applied when not provided' do
      store.record_advisory(advisory_id: 'abc', advisory_types: [:tone_adjustment])
      result = store.evaluate_reaction(observation: { advisory_id: 'abc', content: 'thanks' })
      expect(result[:applied]).to be_nil
    end
  end

  describe '#evaluate_reaction' do
    it 'returns nil when no advisory recorded' do
      expect(store.evaluate_reaction(observation: { content: 'hello' })).to be_nil
    end

    it 'returns nil when advisory types are empty' do
      store.record_advisory(advisory_id: 'test', advisory_types: [])
      expect(store.evaluate_reaction(observation: { content: 'hello' })).to be_nil
    end

    context 'with recorded advisory' do
      before { store.record_advisory(advisory_id: 'test', advisory_types: [:tone_adjustment]) }

      it 'produces deltas for positive feedback' do
        result = store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks, perfect!', direct_address: true, content_length: 20 })
        expect(result[:success]).to be true
        expect(result[:deltas].first[:advisory_type]).to eq('tone_adjustment')
        expect(result[:deltas].first[:new_weight]).to be > 0.5
      end

      it 'produces deltas for negative feedback' do
        result = store.evaluate_reaction(observation: { advisory_id: 'test', content: 'no, wrong', content_length: 5 })
        expect(result[:success]).to be true
        expect(result[:deltas].first[:new_weight]).to be < 0.5
      end

      it 'clears advisory meta after evaluation' do
        store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
        expect(store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })).to be_nil
      end

      it 'marks store as dirty' do
        store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
        expect(store).to be_dirty
      end

      it 'records history entry' do
        store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
        expect(store.history['tone_adjustment']).not_to be_empty
      end

      it 'returns reaction_score as a float between 0.0 and 1.0' do
        result = store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
        expect(result[:reaction_score]).to be_a(Float)
        expect(result[:reaction_score]).to be_between(0.0, 1.0)
      end

      it 'returns applied from recorded advisory' do
        store.mark_clean!
        applied_data = { synapse_ids: [10, 20] }
        store.record_advisory(advisory_id: 'test2', advisory_types: [:tone_adjustment], applied: applied_data)
        result = store.evaluate_reaction(observation: { advisory_id: 'test2', content: 'ok' })
        expect(result[:applied]).to eq(applied_data)
      end
    end

    context 'reaction_score signal ranges' do
      it 'returns reaction_score >= 0.6 for positive feedback' do
        store.record_advisory(advisory_id: 'pos', advisory_types: [:tone_adjustment])
        result = store.evaluate_reaction(observation: { advisory_id: 'pos', content: 'thanks, perfect!', direct_address: true, content_length: 50 })
        expect(result[:reaction_score]).to be >= 0.6
      end

      it 'returns reaction_score <= 0.4 for negative feedback' do
        store.record_advisory(advisory_id: 'neg', advisory_types: [:tone_adjustment])
        result = store.evaluate_reaction(observation: { advisory_id: 'neg', content: 'no, wrong, stop', content_length: 5 })
        expect(result[:reaction_score]).to be <= 0.4
      end

      it 'returns reaction_score between 0.4 and 0.6 for neutral feedback' do
        store.record_advisory(advisory_id: 'neu', advisory_types: [:tone_adjustment])
        result = store.evaluate_reaction(observation: { advisory_id: 'neu', content: 'I see', content_length: 10 })
        expect(result[:reaction_score]).to be_between(0.4, 0.6)
      end
    end

    it 'matches out-of-order feedback to its exchange without consuming the newer advisory' do
      first = { identity: 'alice', exchange_id: 'first' }
      second = { identity: 'alice', exchange_id: 'second' }
      store.record_advisory(advisory_id: 'first', advisory_types: [:tone_adjustment], applied: first)
      store.record_advisory(advisory_id: 'second', advisory_types: [:verbosity_adjustment], applied: second)

      result = store.evaluate_reaction(observation: first.merge(content: 'wrong'))
      expect(result[:applied]).to eq(first)
      expect(store.calibration_weights['tone_adjustment']).to be < 0.5
      expect(store.calibration_weights['verbosity_adjustment']).to eq(0.5)
      expect(store.evaluate_reaction(observation: second.merge(content: 'thanks'))[:applied]).to eq(second)
      expect(store.calibration_weights['verbosity_adjustment']).to be > 0.5
    end

    it 'leaves ambiguous and unattributed feedback ungraded until the exchange is identified' do
      %w[first second].each do |exchange|
        store.record_advisory(advisory_id: exchange, advisory_types: [:tone_adjustment],
                              applied: { identity: 'alice', exchange_id: exchange })
      end

      expect(store.evaluate_reaction(observation: { identity: 'alice', content: 'wrong' })).to be_nil
      expect(store.evaluate_reaction(observation: { exchange_id: 'first', content: 'wrong' })).to be_nil
      expect(store.calibration_weights['tone_adjustment']).to eq(0.5)
      result = store.evaluate_reaction(observation: { identity: 'alice', exchange_id: 'first', content: 'wrong' })
      expect(result[:deltas].first[:new_weight]).to be < 0.5
    end

    it 'does not grade an unattributed advisory using an identified human' do
      store.record_advisory(advisory_id: 'legacy', advisory_types: [:tone_adjustment])
      expect(store.evaluate_reaction(observation: { identity: 'bob', content: 'wrong' })).to be_nil
      expect(store.calibration_weights['tone_adjustment']).to eq(0.5)
    end

    it 'grades an advisory once despite repeated receipt and feedback delivery' do
      applied = { identity: 'alice', exchange_id: 'exchange' }
      2.times do
        store.record_advisory(advisory_id: 'receipt', advisory_types: %i[tone_adjustment tone_adjustment], applied: applied)
      end
      store.evaluate_reaction(observation: applied.merge(content: 'thanks'))
      weight = store.calibration_weights['tone_adjustment']
      store.record_advisory(advisory_id: 'receipt', advisory_types: [:tone_adjustment], applied: applied)

      expect(store.evaluate_reaction(observation: applied.merge(content: 'thanks'))).to be_nil
      expect(store.calibration_weights['tone_adjustment']).to eq(weight)
      expect(store.history['tone_adjustment'].size).to eq(1)
    end

    it 'does not guess which pending legacy advisory a reaction describes' do
      store.record_advisory(advisory_id: 'first', advisory_types: [:tone_adjustment])
      store.record_advisory(advisory_id: 'second', advisory_types: [:verbosity_adjustment])
      expect(store.evaluate_reaction(observation: { content: 'wrong' })).to be_nil
      expect(store.calibration_weights.values).to all(eq(0.5))
    end

    it 'keeps an explicit correction negative despite polite words and positive weak cues' do
      store.update_baseline(latency: 10, length: 20)
      store.record_advisory(advisory_id: 'correction', advisory_types: [:tone_adjustment])
      result = store.evaluate_reaction(observation: {
                                         content: 'thanks, but that is wrong', latency: 1,
                                         content_length: 100, direct_address: true
                                       })
      expect(result[:reaction_score]).to be < 0.5
      expect(store.calibration_weights['tone_adjustment']).to be < 0.5
    end

    it 'treats genuinely delayed terse replies as negative implicit evidence' do
      store.update_baseline(latency: 2, length: 100)
      store.record_advisory(advisory_id: 'delayed', advisory_types: [:tone_adjustment])
      result = store.evaluate_reaction(observation: { content: 'ok', latency: 500, content_length: 2 })
      expect(result[:reaction_score]).to eq(0.325)
      expect(result[:deltas].first[:confidence]).to eq(0.75)
      expect(store.calibration_weights['tone_adjustment']).to be_within(0.000001).of(0.486875)
    end

    it 'expires old receipts without discarding a fresh exchange' do
      now = Time.utc(2026, 10, 29)
      allow(Time).to receive(:now).and_return(now)
      store.record_advisory(advisory_id: 'old', advisory_types: [:tone_adjustment])
      allow(Time).to receive(:now).and_return(now + 3601)
      store.record_advisory(advisory_id: 'fresh', advisory_types: [:verbosity_adjustment])
      expect(store.evaluate_reaction(observation: { advisory_id: 'old', content: 'wrong' })).to be_nil
      store.evaluate_reaction(observation: { advisory_id: 'fresh', content: 'thanks' })
      expect(store.calibration_weights['tone_adjustment']).to eq(0.5)
      expect(store.calibration_weights['verbosity_adjustment']).to be > 0.5
    end
  end

  describe 'single-use evidence' do
    let(:scope) { { agent_id: 'gaia-a', identity: 'reader' } }
    let(:receipt) do
      scope.merge(advisory_id: 'id', conversation_id: 'thread', exchange_id: 'turn', response_id: 'reply',
                  delivery_status: :returned, adjustment_ids: ['format:plain'])
    end
    let(:observation) do
      scope.merge(advisory_id: 'id', exchange_id: 'turn', conversation_id: 'thread',
                  in_reply_to: 'reply', content: 'Perfect!')
    end
    let(:store) { described_class.new(agent_id: 'gaia-a', identity: 'reader') }
    let(:types) { %i[format_adjustment format_adjustment] }

    context 'with an admitted, durably claimed human reply' do
      let(:claim) do
        { receipt_id: 'a' * 64, sequence: 3, advisory_types: types, feedback: :positive,
          applied: receipt.merge(status: 'claimed', feedback_id: 'feedback-marker') }
      end

      it 'replays a result after restart with the original weight and one history entry' do
        result = store.apply_claimed_feedback(**claim)
        expect(result).to include(success: true, replayed: false)
        expect(store.history['format_adjustment'].size).to eq(1)
        encoded = store.to_apollo_entries.first.fetch(:content)
        %w[reader format:plain feedback-marker thread].each { |token| expect(encoded).not_to include(token) }
        restored = described_class.new(**scope)
        expect(restored.restore!(snapshot: Legion::JSON.load(encoded))).to be(true)
        repeated = restored.apply_claimed_feedback(**claim, feedback: 'positive')
        expect(repeated).to eq(result.merge(replayed: true))
        expect(restored.weights).to eq(store.weights)
        expect(restored.history).to eq(store.history)
        expect(restored).not_to be_dirty
        expect(restored.apply_claimed_feedback(**claim, feedback: :negative)).to include(success: false, reason: :receipt_conflict)
        expect(restored.apply_claimed_feedback(**claim, receipt_id: 'b' * 64, sequence: 2)).to include(success: false, reason: :stale_claim)
        expect(restored.weights).to eq(store.weights)
      end

      it 'does not reserve a rejected receipt for a corrected retry' do
        expect(store.apply_claimed_feedback(**claim)).to include(success: true, replayed: false)
        applied = receipt.merge(advisory_id: 'second', exchange_id: 'next', response_id: 'second-reply',
                                status: 'claimed', feedback_id: 'feedback-marker')
        rejected = claim.merge(receipt_id: 'b' * 64, sequence: 4, applied: applied)
        expect(store.apply_claimed_feedback(**rejected)).to include(success: false, reason: :unmatched_claim)

        corrected = rejected.merge(receipt_id: 'c' * 64, sequence: 5,
                                   applied: applied.merge(feedback_id: 'feedback-corrected'))
        expect(store.apply_claimed_feedback(**corrected)).to include(success: true, replayed: false)
        expect(store.apply_claimed_feedback(**corrected)).to include(success: true, replayed: true)
      end

      it 'rejects a restored marker that contradicts an installed replay result' do
        original = store.apply_claimed_feedback(**claim)
        expect(original).to include(success: true, replayed: false)
        rival = described_class.new(**scope)
        expect(rival.apply_claimed_feedback(**claim, feedback: :negative)).to include(success: true, replayed: false)
        snapshot = Legion::JSON.load(rival.to_apollo_entries.first[:content])

        expect(store.restore!(snapshot: snapshot)).to be(false)
        expect(store.apply_claimed_feedback(**claim)).to eq(original.merge(replayed: true))
        expect(store.weights).not_to eq(rival.weights)
      end

      it 'rejects malformed markers, an invalid delivery or a contradictory scope without changing weights' do
        [claim.merge(feedback: :neutral), claim.merge(receipt_id: 'raw'), claim.merge(sequence: 0),
         claim.merge(applied: claim[:applied].merge(identity: 'other')), claim.merge(applied: claim[:applied].merge(delivery_status: 'failed')),
         claim.merge(applied: claim[:applied].merge(status: 'pending'))].each do |attempt|
          expect(store.apply_claimed_feedback(**attempt)).to include(success: false)
        end
        initial = store.weights
        snapshot = Legion::JSON.load(store.to_apollo_entries.first[:content])
        expect(store.restore!(snapshot: snapshot.merge(claims: [{ sequence: 3, score: 42 }]))).to be(false)
        expect(store.weights).to eq(initial)
        expect(store.history).to be_empty
      end

      it 'offers the typed operation only on the local client and credits duplicate concurrent calls once' do
        client = Legion::Extensions::Agentic::Social::Calibration::Client.new
        runner = Legion::Extensions::Agentic::Social::Calibration::Runners::Calibration
        expect(runner).not_to respond_to(:apply_claimed_feedback)
        expect(client.apply_claimed_feedback(**scope, **claim, identity: 'other')).to include(success: false)
        results = Array.new(4) { Thread.new { client.apply_claimed_feedback(**scope, **claim) } }.map(&:value)
        expect(results.count { |row| row[:success] && !row[:replayed] }).to eq(1)
        expect(results.count { |row| row[:replayed] }).to eq(3)
        expect(client.calibration_stats(**scope)[:history_counts]).to eq('format_adjustment' => 1)
      end

      it 'reports a new credit separately from replay and conflicting evidence' do
        client = Legion::Extensions::Agentic::Social::Calibration::Client.new
        logger = client.log
        expect(logger).to receive(:info).with(include('accepted=true replayed=false duration_ms=')).once.and_call_original
        expect(logger).to receive(:info).with(include('accepted=true replayed=true duration_ms=')).once.and_call_original
        expect(logger).to receive(:warn).with(include('reason=receipt_conflict')).and_call_original
        expect(logger).not_to receive(:info).with(include(claim[:receipt_id])).and_call_original
        2.times { client.apply_claimed_feedback(**scope, **claim) }
        conflict = client.apply_claimed_feedback(**scope, **claim, feedback: :negative)
        expect(conflict).to include(success: false, reason: :receipt_conflict)
      end
    end

    it 'requires a delivered application on the intended scope' do
      [nil, {}, receipt.merge(adjustment_ids: []), receipt.merge(delivery_status: :cancelled),
       receipt.merge(agent_id: 'other'), receipt.merge(identity: 'other'), receipt.merge(advisory_id: 'other')].each do |invalid|
        expect(store.record_advisory(advisory_id: 'id', advisory_types: types, applied: invalid)).to be false
      end
      expect(store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)).to be true
      expect(store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)).to be false
    end

    it 'refuses missing or contradictory correlation and preserves the original receipt' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      %i[advisory_id identity agent_id conversation_id exchange_id].each do |key|
        expect(store.evaluate_reaction(observation: observation.except(key))).to be_nil
        expect(store.evaluate_reaction(observation: observation.merge(key => 'wrong'))).to be_nil
      end
      %i[in_reply_to response_id response_exchange_id].each do |key|
        expect(store.evaluate_reaction(observation: observation.merge(key => 'wrong'))).to be_nil
      end
      expect(store).not_to be_dirty
      expect(store.evaluate_reaction(observation: observation)).to include(success: true, applied: receipt)
    end

    it 'does not grade neutral feedback or mistake response timing, length or success for a vote' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      store.update_baseline(latency: 10.0, length: 20)
      technical = observation.merge(content: 'No failures, thanks', content_length: 9999, latency: 0.1, direct_address: true,
                                    success: true, explicit_feedback: :positive)
      expect(store.evaluate_reaction(observation: technical)).to include(skipped: :neutral_feedback, deltas: [])
      expect(store.evaluate_reaction(observation: observation.merge(role: :tool))).to include(skipped: :neutral_feedback)
      expect(store.calibration_weights.values.uniq).to eq([0.5])
      expect(store.history).to be_empty
      expect(store).not_to be_dirty

      actual = observation.merge(content: 'Actually, use Markdown instead.')
      expect(store.evaluate_reaction(observation: actual)).to include(feedback: :correction)
      expect(store.calibration_weights['format_adjustment']).to be < 0.5
    end

    it 'awards each advisory type once even when two callbacks race' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      threads = Array.new(8) { Thread.new { store.evaluate_reaction(observation: observation) } }
      expect(threads.filter_map(&:value).size).to eq(1)
      expect(store.history['format_adjustment'].size).to eq(1)
      expect(store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)).to be false
    end

    it 'rejects attempts to reuse the same feedback event on another response' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      second = receipt.merge(advisory_id: 'second', exchange_id: 'next', response_id: 'next-reply')
      store.record_advisory(advisory_id: 'second', advisory_types: types, applied: second)
      first_vote = observation.merge(feedback_id: 'event')
      expect(store.evaluate_reaction(observation: first_vote)).to include(success: true)
      replay = first_vote.merge(advisory_id: 'second', exchange_id: 'next', in_reply_to: 'next-reply')
      expect(store.evaluate_reaction(observation: replay)).to be_nil
      expect(store.evaluate_reaction(observation: replay.merge(feedback_id: 'other'))).to include(success: true)
    end

    it 'expires unconfirmed receipts without applying credit' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      allow(Time).to receive(:now).and_return(Time.now + Legion::Extensions::Agentic::Social.default_settings[:calibration][:advisory_ttl_seconds] + 1)
      expect(store.evaluate_reaction(observation: observation)).to be_nil
      expect(store.history).to be_empty
    end

    it 'restores validated private weights, baselines and history in one operation' do
      store.update_baseline(latency: 2, length: 4)
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      store.evaluate_reaction(observation: observation)
      snapshot, row = store.to_apollo_entries.map { |entry| Legion::JSON.load(entry[:content]) }
      events = row[:events].map { |event| event.transform_keys(&:to_s) }
      history = { row[:advisory_type] => events }
      fresh = described_class.new(**scope)
      expect(fresh.restore!(snapshot: snapshot, history: history, trace_id: 'trace')).to be(true)
      events.first['timestamp'].clear
      events.clear
      expect(fresh.history).to eq(store.history)
      expect(fresh.weights).to eq(store.weights)
      expect(Legion::JSON.load(fresh.to_apollo_entries.first[:content])[:baselines]).to eq(snapshot[:baselines])
    end

    it 'rejects a foreign, malformed, excessive or erased snapshot without partially updating weights' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      store.evaluate_reaction(observation: observation)
      snapshot = Legion::JSON.load(store.to_apollo_entries.first[:content])
      fresh = described_class.new(**scope)
      initial = fresh.weights
      event = store.history.fetch('format_adjustment').first
      expect(fresh.restore!(snapshot: snapshot.merge(calibration_scope: 'foreign'), history: store.history)).to be(false)
      expect(fresh.restore!(snapshot: snapshot.merge(baselines: { avg_latency: -1 }), history: store.history)).to be(false)
      [[], { 'other' => [event] }, { 'format_adjustment' => [event.merge('confidence' => Float::NAN)] },
       { 'format_adjustment' => [event.merge('content' => 'raw')] }, { 'format_adjustment' => [event] * 51 }].each do |history|
        expect(fresh.restore!(snapshot: snapshot, history: history)).to be(false)
      end
      expect(fresh.weights).to eq(initial)
      expect(fresh.history).to be_empty
      fresh.erase!
      expect(fresh.restore!(snapshot: snapshot, history: store.history)).to be(false)
    end

    it 'snapshots only private bounded calibration data and reads back only for the same agent and human' do
      store.record_advisory(advisory_id: 'id', advisory_types: types, applied: receipt)
      store.evaluate_reaction(observation: observation)
      entry = store.to_apollo_entries.first
      expect(entry[:access_scope]).to eq('private')
      expect(entry[:content]).not_to include('Perfect!', 'reader', 'format:plain', 'gaia-a')
      view = double('owner query', query: { success: true, results: [entry] })
      expect(described_class.new(identity: 'other', agent_id: 'gaia-a').from_apollo(store: view)).to be false
      expect(described_class.new(identity: 'reader', agent_id: 'other').from_apollo(store: view)).to be false
      fresh = described_class.new(agent_id: 'gaia-a', identity: 'reader')
      expect(fresh.from_apollo(store: view)).to be true
      expect(fresh.calibration_weights).to eq(store.calibration_weights)
    end
  end

  describe '#detect_explicit_feedback' do
    it 'detects positive' do
      expect(store.detect_explicit_feedback(content: 'thanks for that')).to eq(:positive)
      expect(store.detect_explicit_feedback(content: 'exactly what I needed')).to eq(:positive)
    end

    it 'detects negative' do
      expect(store.detect_explicit_feedback(content: 'no that is wrong')).to eq(:negative)
      expect(store.detect_explicit_feedback(content: "didn't ask for that")).to eq(:negative)
    end

    it 'returns neutral for ambiguous' do
      expect(store.detect_explicit_feedback(content: 'I see')).to eq(:neutral)
      expect(store.detect_explicit_feedback(content: 'interesting')).to eq(:neutral)
    end
  end

  describe '#calibration_weights' do
    it 'returns a copy' do
      weights = store.calibration_weights
      weights['tone_adjustment'] = 999
      expect(store.calibration_weights['tone_adjustment']).to eq(0.5)
    end
  end

  describe '#update_baseline' do
    it 'initializes baselines on first call' do
      store.update_baseline(latency: 2.0, length: 100)
      entries = store.to_apollo_entries
      weights_entry = entries.find { |e| e[:tags].include?('weights') }
      parsed = Legion::JSON.load(weights_entry[:content])
      expect(parsed[:baselines][:avg_latency]).to eq(2.0)
    end

    it 'applies EMA on subsequent calls' do
      store.update_baseline(latency: 2.0, length: 100)
      store.update_baseline(latency: 4.0, length: 200)
      entries = store.to_apollo_entries
      weights_entry = entries.find { |e| e[:tags].include?('weights') }
      parsed = Legion::JSON.load(weights_entry[:content])
      expect(parsed[:baselines][:avg_latency]).to be_between(2.0, 4.0)
    end

    it 'does not turn missing measurements into a zero baseline' do
      store.update_baseline(latency: 10, length: 100)
      store.update_baseline(latency: nil, length: nil)
      store.record_advisory(advisory_id: 'baseline', advisory_types: [:tone_adjustment])
      result = store.evaluate_reaction(observation: { latency: 7.5, content_length: 48 })
      expect(result[:reaction_score]).to eq(0.525)
      expect(result[:deltas].first[:confidence]).to eq(0.5)
      expect(store.calibration_weights['tone_adjustment']).to be_within(0.000001).of(0.50125)
    end
  end

  describe '#to_apollo_entries' do
    it 'produces a weights entry with partner tag' do
      entries = store.to_apollo_entries
      weights_entry = entries.find { |e| e[:tags].include?('weights') }
      expect(weights_entry).not_to be_nil
      expect(weights_entry[:tags]).to include('bond', 'calibration', 'weights', 'partner')
    end

    it 'produces history entries after evaluation' do
      store.record_advisory(advisory_id: 'test', advisory_types: [:tone_adjustment])
      store.evaluate_reaction(observation: { advisory_id: 'test', content: 'thanks' })
      entries = store.to_apollo_entries
      history_entries = entries.select { |e| e[:tags].include?('history') }
      expect(history_entries).not_to be_empty
    end
  end

  describe '#from_apollo' do
    let(:mock_store) { double('store') }

    it 'restores weights from Apollo Local' do
      content = Legion::JSON.dump({ 'weights' => { 'tone_adjustment' => 0.8 }, 'baselines' => {}, 'updated_at' => Time.now.utc.iso8601 })
      allow(mock_store).to receive(:query).and_return({ success: true, results: [{ content: content, confidence: 0.9 }] })
      expect(store.from_apollo(store: mock_store)).to be true
      expect(store.weights['tone_adjustment']).to eq(0.8)
    end

    it 'returns false when no data' do
      allow(mock_store).to receive(:query).and_return({ success: true, results: [] })
      expect(store.from_apollo(store: mock_store)).to be false
    end

    it 'does not mask programming errors during restoration' do
      allow(mock_store).to receive(:query).and_raise(ArgumentError, 'bad keyword')
      expect { store.from_apollo(store: mock_store) }.to raise_error(ArgumentError, 'bad keyword')
    end

    it 'does not log the private snapshot on a decoding error' do
      allow(mock_store).to receive(:query).and_return({ success: true, results: [{ content: '{private details' }] })
      expect(store).to receive(:handle_exception).with(
        an_instance_of(Legion::JSON::ParseError), level: :warn, operation: :decode_calibration
      ) do |error|
        expect(error.message).not_to include('private details')
        expect(error.data).to be_nil
        expect(error.cause).to be_nil
        expect(error.backtrace).not_to be_empty
        expect(error.backtrace.join).not_to include('/', 'private details')
      end
      expect(store.from_apollo(store: mock_store)).to be(false)
    end

    it 'returns false on error' do
      allow(mock_store).to receive(:query).and_raise(Sequel::DatabaseError, 'boom')
      expect(store.from_apollo(store: mock_store)).to be false
    end
  end
end
