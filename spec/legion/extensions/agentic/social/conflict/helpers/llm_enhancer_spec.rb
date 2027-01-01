# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer do
  def assistant_response(message:, **)
    Legion::LLM::Inference::Response.build(
      request_id: 'request', conversation_id: 'thread', stop: { reason: :end_turn }, message: { role: :assistant }.merge(message)
    )
  end

  before { allow(Legion::LLM).to receive(:started?).and_return(true) }

  it 'uses direct canonical chat without the LLM helper wrapper' do
    expect(described_class.singleton_class.ancestors).to include(Legion::Logging::Helper)
    expect(described_class.singleton_class.ancestors).not_to include(Legion::LLM::Helper)
  end

  it 'skips both prompts when the inference service has not started' do
    allow(Legion::LLM).to receive(:started?).and_return(false)
    expect(Legion::LLM).not_to receive(:chat)
    expect(described_class.suggest_resolution(description: 'test', severity: :high, exchanges: [])).to be_nil
    expect(described_class.analyze_stale_conflict(description: 'test', severity: :low, age_hours: 28, exchange_count: 1)).to be_nil
  end

  it 'propagates programming errors during the connectivity check' do
    failure = NoMethodError.new('broken status check')
    allow(Legion::LLM).to receive(:started?).and_raise(failure)
    expect { described_class.suggest_resolution(description: 'test', severity: :high, exchanges: []) }.to(raise_error do |error|
      expect(error).to equal(failure)
    end)
  end

  it 'reports a connectivity failure once before any provider call' do
    failure = IOError.new('unavailable')
    allow(Legion::LLM).to receive(:started?).and_raise(failure)
    expect(Legion::LLM).not_to receive(:chat)
    expect(described_class).to receive(:handle_exception).once.with(equal(failure), level: :warn, operation: :suggest_resolution)
    expect(described_class.suggest_resolution(description: 'test', severity: :high, exchanges: [])).to be_nil
  end

  describe '.suggest_resolution' do
    let(:fake_response) do
      assistant_response(message: { content: <<~TEXT })
        OUTCOME: resolved
        NOTES: Both parties agreed to table the discussion for 48 hours. The agent will document its reasoning and the human partner will review before resuming.
      TEXT
    end

    before do
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'reports a provider failure once without resubmitting the prompt' do
      failure = Legion::LLM::LLMError.new('provider unavailable')
      expect(described_class.log).to receive(:unknown).once.ordered
      expect(Legion::LLM).to receive(:chat).once.ordered.and_raise(failure)
      expect(described_class).to receive(:handle_exception).once.with(equal(failure), level: :warn, operation: :suggest_resolution)
      expect(described_class.suggest_resolution(description: 'test', severity: :high, exchanges: [])).to be_nil
    end

    it 'omits the marker when prompt construction fails before dispatch' do
      allow(described_class).to receive(:build_suggest_resolution_prompt).and_raise(ArgumentError, 'invalid prompt')
      expect(described_class.log).not_to receive(:unknown)
      expect(Legion::LLM).not_to receive(:chat)
      expect { described_class.suggest_resolution(description: 'test', severity: :high, exchanges: []) }.to raise_error(ArgumentError)
    end

    it 'does not swallow errors in the inference invocation' do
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
        assistant_response(message: { content: "OUTCOME: deferred\nNOTES: Issue requires more context before resolution." })
      )
      result = described_class.suggest_resolution(
        description: 'Ongoing concern', severity: :medium, exchanges: []
      )
      expect(result[:suggested_outcome]).to eq(:deferred)
    end

    it 'handles escalated outcome' do
      allow(Legion::LLM).to receive(:chat).and_return(
        assistant_response(message: { content: "OUTCOME: escalated\nNOTES: Critical disagreement requires governance council review." })
      )
      result = described_class.suggest_resolution(
        description: 'Safety concern', severity: :critical, exchanges: []
      )
      expect(result[:suggested_outcome]).to eq(:escalated)
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(assistant_response(message: { content: nil })) }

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
        Legion::LLM::Inference::Response.build(
          request_id: 'request', conversation_id: 'thread', stop: { reason: :stop_sequence },
          message: { role: :assistant, content: "OUTCOME: resolved\nNOTES: Native dispatch resolved the conflict directly." }
        )
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'sends the user prompt and system instructions once with registered tools available' do
        expect(Legion::LLM).to receive(:chat).once do |**arguments|
          expect(arguments).to include(
            message: a_string_including('Agent and human disagree'), system: described_class::SYSTEM_PROMPT,
            caller: { extension: 'lex-agentic-social', mode: :conflict }, debate: false
          )
          expect(arguments).not_to have_key(:tools)
          expect(arguments).not_to have_key(:tool_choice)
          native_response
        end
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
        expect(native_response).not_to respond_to(:ask)
        expect(Legion::LLM).not_to receive(:ask)
        expect(Legion::LLM).to receive(:chat).once.and_return(native_response)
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
      assistant_response(message: { content: <<~TEXT })
        RECOMMENDATION: escalate
        ANALYSIS: This conflict has persisted for 36 hours without progress. The critical severity and lack of exchanges suggests governance council intervention.
      TEXT
    end

    before do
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
        assistant_response(message: { content: "RECOMMENDATION: retry\nANALYSIS: The conflict may be resolvable with a fresh attempt after cooling off." })
      )
      result = described_class.analyze_stale_conflict(
        description: 'Minor dispute', severity: :low, age_hours: 25.0, exchange_count: 1
      )
      expect(result[:recommendation]).to eq(:retry)
    end

    it 'handles close recommendation' do
      allow(Legion::LLM).to receive(:chat).and_return(
        assistant_response(message: { content: "RECOMMENDATION: close\nANALYSIS: The issue is no longer relevant and can be safely closed." })
      )
      result = described_class.analyze_stale_conflict(
        description: 'Old dispute', severity: :low, age_hours: 48.0, exchange_count: 0
      )
      expect(result[:recommendation]).to eq(:close)
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(assistant_response(message: { content: nil })) }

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
        Legion::LLM::Inference::Response.build(
          request_id: 'request', conversation_id: 'thread', stop: { reason: :stop_sequence },
          message: { role: :assistant, content: "RECOMMENDATION: escalate\nANALYSIS: Native dispatch recommends escalation." }
        )
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'sends the user prompt and system instructions once with registered tools available' do
        expect(Legion::LLM).to receive(:chat).once do |**arguments|
          expect(arguments).to include(
            message: a_string_including('Stale safety concern'), system: described_class::SYSTEM_PROMPT,
            caller: { extension: 'lex-agentic-social', mode: :conflict }, debate: false
          )
          expect(arguments).not_to have_key(:tools)
          expect(arguments).not_to have_key(:tool_choice)
          native_response
        end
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
        expect(native_response).not_to respond_to(:ask)
        expect(Legion::LLM).not_to receive(:ask)
        expect(Legion::LLM).to receive(:chat).once.and_return(native_response)
        result = described_class.analyze_stale_conflict(
          description: 'Stale safety concern', severity: :high, age_hours: 40.0, exchange_count: 1
        )
        expect(result[:recommendation]).to eq(:escalate)
      end
    end
  end
end
