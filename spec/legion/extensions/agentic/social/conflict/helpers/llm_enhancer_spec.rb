# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer do
  it 'propagates a programming error in the optional host' do
    stub_const('Legion::LLM', Module.new)
    allow(Legion::LLM).to receive(:started?).and_raise(NoMethodError, 'missing dependency')
    expect { described_class.available? }.to raise_error(NoMethodError, 'missing dependency')
  end

  describe '.available?' do
    context 'when Legion::LLM is not defined' do
      it 'returns a falsy value' do
        # Legion::LLM is not defined in the test environment
        expect(described_class.available?).to be_falsy
      end
    end

    context 'when Legion::LLM is defined but not started' do
      before do
        stub_const('Legion::LLM', double(started?: false))
      end

      it 'returns false' do
        expect(described_class.available?).to be false
      end
    end

    context 'when Legion::LLM is started' do
      before do
        stub_const('Legion::LLM', double(started?: true))
      end

      it 'returns true' do
        expect(described_class.available?).to be true
      end
    end

    context 'when an error is raised' do
      before do
        stub_const('Legion::LLM', Module.new)
        allow(Legion::LLM).to receive(:started?).and_raise(IOError)
      end

      it 'returns false' do
        expect(described_class.available?).to be false
      end
    end
  end

  describe '.suggest_resolution' do
    let(:fake_response) do
      double(message: { content: <<~TEXT })
        OUTCOME: resolved
        NOTES: Both parties agreed to table the discussion for 48 hours. The agent will document its reasoning and the human partner will review before resuming.
      TEXT
    end

    before do
      stub_const('Legion::LLM', Module.new)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'reports a provider failure once without resubmitting the prompt' do
      stub_const('Legion::LLM::LLMError', Class.new(StandardError))
      failure = Legion::LLM::LLMError.new('provider unavailable')
      expect(Legion::LLM).to receive(:chat).once.and_raise(failure)
      expect(described_class).to receive(:handle_exception).with(failure, level: :warn, operation: :suggest_resolution)
      expect(described_class.suggest_resolution(description: 'test', severity: :high, exchanges: [])).to be_nil
    end

    it 'does not swallow errors in the inference invocation' do
      stub_const('Legion::LLM::LLMError', Class.new(StandardError))
      allow(Legion::LLM).to receive(:chat).and_raise(ArgumentError, 'bad input')
      expect { described_class.suggest_resolution(description: 'test', severity: :high, exchanges: []) }.to raise_error(ArgumentError, 'bad input')
    end

    it 'returns resolution_notes and suggested_outcome' do
      result = described_class.suggest_resolution(
        description: 'Agent and human disagree on approach',
        severity:    :high,
        exchanges:   [{ speaker: :agent, message: 'I think we should proceed' },
                      { speaker: :human, message: 'I disagree with that approach' }]
      )
      expect(result).to be_a(Hash)
      expect(result[:resolution_notes]).to be_a(String)
      expect(result[:resolution_notes]).not_to be_empty
      expect(result[:suggested_outcome]).to eq(:resolved)
    end

    it 'handles deferred outcome' do
      allow(Legion::LLM).to receive(:chat).and_return(
        double(message: { content: "OUTCOME: deferred\nNOTES: Issue requires more context before resolution." })
      )
      result = described_class.suggest_resolution(
        description: 'Ongoing concern', severity: :medium, exchanges: []
      )
      expect(result[:suggested_outcome]).to eq(:deferred)
    end

    it 'handles escalated outcome' do
      allow(Legion::LLM).to receive(:chat).and_return(
        double(message: { content: "OUTCOME: escalated\nNOTES: Critical disagreement requires governance council review." })
      )
      result = described_class.suggest_resolution(
        description: 'Safety concern', severity: :critical, exchanges: []
      )
      expect(result[:suggested_outcome]).to eq(:escalated)
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil })) }

      it 'returns nil' do
        result = described_class.suggest_resolution(
          description: 'test', severity: :low, exchanges: []
        )
        expect(result).to be_nil
      end
    end

    context 'when LLM raises an error' do
      before { allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'LLM unavailable') }

      it 'returns nil and logs a warning' do
        expect(described_class).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :suggest_resolution)
        result = described_class.suggest_resolution(
          description: 'test', severity: :low, exchanges: []
        )
        expect(result).to be_nil
      end
    end

    context 'when the inference host returns a message envelope' do
      let(:native_response) do
        double(message: { content: "OUTCOME: resolved\nNOTES: Native dispatch resolved the conflict directly." })
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'calls Legion::LLM.chat with system and user messages' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(
            message: array_including(
              hash_including(role: 'system'),
              hash_including(role: 'user')
            )
          )
        ).and_return(native_response)
        described_class.suggest_resolution(
          description: 'Agent and human disagree',
          severity:    :medium,
          exchanges:   []
        )
      end

      it 'calls Legion::LLM.chat with caller metadata' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(caller: { extension: 'lex-agentic-social', mode: :conflict })
        ).and_return(native_response)
        described_class.suggest_resolution(
          description: 'Agent and human disagree',
          severity:    :medium,
          exchanges:   []
        )
      end

      it 'uses the content directly without calling ask' do
        expect(native_response).not_to receive(:ask)
        result = described_class.suggest_resolution(
          description: 'Agent and human disagree',
          severity:    :medium,
          exchanges:   []
        )
        expect(result[:suggested_outcome]).to eq(:resolved)
      end
    end
  end

  describe '.analyze_stale_conflict' do
    let(:fake_response) do
      double(message: { content: <<~TEXT })
        RECOMMENDATION: escalate
        ANALYSIS: This conflict has persisted for 36 hours without progress. The critical severity and lack of exchanges suggests governance council intervention.
      TEXT
    end

    before do
      stub_const('Legion::LLM', Module.new)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'returns analysis and recommendation' do
      result = described_class.analyze_stale_conflict(
        description:    'Critical safety disagreement',
        severity:       :critical,
        age_hours:      36.5,
        exchange_count: 2
      )
      expect(result).to be_a(Hash)
      expect(result[:analysis]).to be_a(String)
      expect(result[:analysis]).not_to be_empty
      expect(result[:recommendation]).to eq(:escalate)
    end

    it 'handles retry recommendation' do
      allow(Legion::LLM).to receive(:chat).and_return(
        double(message: { content: "RECOMMENDATION: retry\nANALYSIS: The conflict may be resolvable with a fresh attempt after cooling off." })
      )
      result = described_class.analyze_stale_conflict(
        description: 'Minor dispute', severity: :low, age_hours: 25.0, exchange_count: 1
      )
      expect(result[:recommendation]).to eq(:retry)
    end

    it 'handles close recommendation' do
      allow(Legion::LLM).to receive(:chat).and_return(
        double(message: { content: "RECOMMENDATION: close\nANALYSIS: The issue is no longer relevant and can be safely closed." })
      )
      result = described_class.analyze_stale_conflict(
        description: 'Old dispute', severity: :low, age_hours: 48.0, exchange_count: 0
      )
      expect(result[:recommendation]).to eq(:close)
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil })) }

      it 'returns nil' do
        result = described_class.analyze_stale_conflict(
          description: 'test', severity: :low, age_hours: 25.0, exchange_count: 0
        )
        expect(result).to be_nil
      end
    end

    context 'when LLM raises an error' do
      before { allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'connection refused') }

      it 'returns nil and logs a warning' do
        expect(described_class).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :analyze_stale_conflict)
        result = described_class.analyze_stale_conflict(
          description: 'test', severity: :medium, age_hours: 30.0, exchange_count: 3
        )
        expect(result).to be_nil
      end
    end

    context 'when the inference host returns a message envelope' do
      let(:native_response) do
        double(message: { content: "RECOMMENDATION: escalate\nANALYSIS: Native dispatch recommends escalation." })
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'calls Legion::LLM.chat with system and user messages' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(
            message: array_including(
              hash_including(role: 'system'),
              hash_including(role: 'user')
            )
          )
        ).and_return(native_response)
        described_class.analyze_stale_conflict(
          description: 'Stale safety concern', severity: :high, age_hours: 40.0, exchange_count: 1
        )
      end

      it 'calls Legion::LLM.chat with caller metadata' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(caller: { extension: 'lex-agentic-social', mode: :conflict })
        ).and_return(native_response)
        described_class.analyze_stale_conflict(
          description: 'Stale safety concern', severity: :high, age_hours: 40.0, exchange_count: 1
        )
      end

      it 'uses the content directly without calling ask' do
        expect(native_response).not_to receive(:ask)
        result = described_class.analyze_stale_conflict(
          description: 'Stale safety concern', severity: :high, age_hours: 40.0, exchange_count: 1
        )
        expect(result[:recommendation]).to eq(:escalate)
      end
    end
  end
end
