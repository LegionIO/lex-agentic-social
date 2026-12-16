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
      result = client.update_calibration(observation: { content: 'thanks', direct_address: true, content_length: 20 })
      expect(result[:success]).to be true
      expect(result[:deltas]).not_to be_empty
    end

    it 'returns reaction_score in result when advisory recorded' do
      client.record_advisory_meta(advisory_id: 'test', advisory_types: [:tone_adjustment])
      result = client.update_calibration(observation: { content: 'thanks', direct_address: true, content_length: 20 })
      expect(result).to have_key(:reaction_score)
      expect(result[:reaction_score]).to be_a(Float)
    end

    it 'returns applied in result when advisory recorded with applied kwarg' do
      applied_data = { synapse_ids: [5, 6] }
      client.record_advisory_meta(advisory_id: 'test', advisory_types: [:tone_adjustment], applied: applied_data)
      result = client.update_calibration(observation: { content: 'thanks', direct_address: true, content_length: 20 })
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
      eval_result = client.update_calibration(observation: { content: 'thanks', content_length: 10 })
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

  describe '#extract_preferences_via_llm' do
    it 'skips when LLM unavailable' do
      result = client.extract_preferences_via_llm
      expect(result[:skipped]).to eq(:llm_unavailable)
    end

    it 'stores symbol-keyed parsed preferences with domain and value intact' do
      mock_local = double('apollo_local')
      stub_const('Legion::Apollo', Module.new)
      stub_const('Legion::Apollo::Local', mock_local)
      allow(mock_local).to receive(:started?).and_return(true)
      allow(mock_local).to receive(:upsert)

      client.send(:store_llm_preferences, [{ domain: 'tone', value: 'concise', confidence: 0.8 }])

      expect(mock_local).to have_received(:upsert) do |args|
        content = Legion::JSON.load(args[:content])
        expect(content[:domain]).to eq('tone')
        expect(content[:value]).to eq('concise')
        expect(args[:tags]).to include('preference:tone')
        expect(args[:confidence]).to eq(0.8)
      end
    end
  end

  describe '#retrieve_from_memory' do
    it 'returns empty array when lex-agentic-memory is not loaded' do
      result = client.send(:retrieve_from_memory)
      expect(result).to eq([])
    end
  end

  describe '#retrieve_from_apollo_local' do
    it 'returns empty array when Apollo Local is not available' do
      result = client.send(:retrieve_from_apollo_local)
      expect(result).to eq([])
    end

    it 'maps Apollo Local entries to trace-compatible hashes when available' do
      mock_local = double('apollo_local')
      stub_const('Legion::Apollo', Module.new)
      stub_const('Legion::Apollo::Local', mock_local)
      allow(mock_local).to receive(:started?).and_return(true)
      allow(mock_local).to receive(:query_by_tags).with(tags: ['partner_interaction'], limit: 50).and_return({
                                                                                                               success: true,
                                                                                                               results: [{
                                                                                                                 content:    'hello partner',
                                                                                                                 tags:       ['partner_interaction'],
                                                                                                                 confidence: 0.8
                                                                                                               }],
                                                                                                               count:   1
                                                                                                             })

      result = client.send(:retrieve_from_apollo_local)
      expect(result).to be_an(Array)
      expect(result.size).to eq(1)
      expect(result.first[:content]).to eq('hello partner')
      expect(result.first[:confidence]).to eq(0.8)
    end

    it 'returns empty array and logs warning when Apollo Local raises' do
      mock_local = double('apollo_local')
      stub_const('Legion::Apollo', Module.new)
      stub_const('Legion::Apollo::Local', mock_local)
      allow(mock_local).to receive(:started?).and_return(true)
      allow(mock_local).to receive(:query_by_tags).and_raise(StandardError, 'db error')
      allow(Legion::Logging).to receive(:warn)

      result = client.send(:retrieve_from_apollo_local)
      expect(result).to eq([])
      expect(Legion::Logging).to have_received(:warn).with(a_string_including('retrieve_from_apollo_local'))
    end
  end

  describe '#retrieve_interaction_traces' do
    it 'falls through to Apollo Local when memory returns no traces' do
      allow(client).to receive(:retrieve_from_memory).and_return([])
      allow(client).to receive(:retrieve_from_apollo_local).and_return([{ content: 'trace', tags: [], confidence: 0.5 }])

      result = client.send(:retrieve_interaction_traces)
      expect(result).not_to be_empty
      expect(result.first[:content]).to eq('trace')
    end

    it 'returns memory traces directly without calling Apollo Local when memory has results' do
      memory_trace = { content: 'memory trace', tags: ['partner_interaction'], recorded_at: Time.now }
      allow(client).to receive(:retrieve_from_memory).and_return([memory_trace])
      expect(client).not_to receive(:retrieve_from_apollo_local)

      result = client.send(:retrieve_interaction_traces)
      expect(result).to eq([memory_trace])
    end
  end

  describe '#promote_partner_knowledge' do
    it 'skips when Apollo Local unavailable' do
      result = client.promote_partner_knowledge
      expect(result[:skipped]).to eq(:local_unavailable)
    end

    it 'skips when Legion is shutting down' do
      allow(Legion::Settings).to receive(:dig).with(:client, :shutting_down).and_return(true)

      result = client.promote_partner_knowledge
      expect(result[:skipped]).to eq(:shutting_down)
    end

    it 'stops when Apollo Local becomes unavailable between tag groups' do
      mock_local = double('apollo_local')
      stub_const('Legion::Apollo', Module.new)
      stub_const('Legion::Apollo::Local', mock_local)
      allow(Legion::Settings).to receive(:dig).with(:client, :shutting_down).and_return(false)
      allow(mock_local).to receive(:started?).and_return(true, true, false)
      expect(mock_local).to receive(:promote_to_global)
        .with(
          tags:           Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::PROMOTABLE_TAGS.first,
          min_confidence: Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::PROMOTION_MIN_CONFIDENCE
        )
        .once
        .and_return({ success: true, promoted: 2 })

      result = client.promote_partner_knowledge
      expect(result[:promoted]).to eq(2)
      expect(result[:stopped]).to eq(:local_unavailable)
    end
  end

  describe '#sync_partner_knowledge' do
    it 'returns combined results' do
      result = client.sync_partner_knowledge
      expect(result[:success]).to be true
      expect(result[:results]).to have_key(:preferences)
      expect(result[:results]).to have_key(:promotion)
    end
  end

  describe '#store_llm_preferences' do
    let(:preferences) do
      [{ 'domain' => 'communication', 'value' => 'direct', 'confidence' => 0.8 }]
    end

    before do
      mock_local = double('apollo_local')
      stub_const('Legion::Apollo', Module.new)
      stub_const('Legion::Apollo::Local', mock_local)
      allow(mock_local).to receive(:started?).and_return(true)
      allow(mock_local).to receive(:upsert).and_return({ success: true })
    end

    it 'passes access_scope: private to Apollo::Local.upsert' do
      mock_local = Legion::Apollo::Local
      client.send(:store_llm_preferences, preferences)
      expect(mock_local).to have_received(:upsert).with(
        hash_including(access_scope: 'private')
      )
    end

    it 'passes content and tags to Apollo::Local.upsert' do
      mock_local = Legion::Apollo::Local
      client.send(:store_llm_preferences, preferences)
      expect(mock_local).to have_received(:upsert).with(
        hash_including(
          content: a_string_including('direct'),
          tags:    array_including('preference', 'preference:communication')
        )
      )
    end

    it 'does not inject process identity as the owner' do
      stub_const('Legion::Identity::Process', Module.new do
        extend self

        define_method(:identity_hash) do
          { canonical_name: 'daemon', db_principal_id: 999, db_identity_id: 888 }
        end
      end)
      mock_local = Legion::Apollo::Local
      client.send(:store_llm_preferences, preferences)
      expect(mock_local).to have_received(:upsert).with(
        hash_including(identity_principal_id: nil)
      )
    end
  end
end
