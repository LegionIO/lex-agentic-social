# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::LlmEnhancer do
  subject(:enhancer) { described_class }

  let(:foundations) { { care: 0.5, fairness: 0.6, loyalty: 0.4, authority: 0.5, sanctity: 0.4, liberty: 0.5 } }

  let(:options) do
    [
      { id: 'opt_a', description: 'Prioritize care', foundations: %i[care fairness] },
      { id: 'opt_b', description: 'Follow rules',    foundations: %i[authority loyalty] }
    ]
  end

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
    expect(described_class.evaluate_action(action: :test, description: 'test', foundations: foundations)).to be_nil
    expect(described_class.resolve_dilemma(dilemma_description: 'test', options: options, framework: :care)).to be_nil
  end

  it 'propagates programming errors during the connectivity check' do
    failure = NoMethodError.new('broken status check')
    allow(Legion::LLM).to receive(:started?).and_raise(failure)
    expect { described_class.evaluate_action(action: :test, description: 'test', foundations: foundations) }.to(raise_error do |error|
      expect(error).to equal(failure)
    end)
  end

  it 'reports a connectivity failure once before any provider call' do
    failure = IOError.new('unavailable')
    allow(Legion::LLM).to receive(:started?).and_raise(failure)
    expect(Legion::LLM).not_to receive(:chat)
    expect(described_class).to receive(:handle_exception).once.with(equal(failure), level: :warn, operation: :evaluate_action)
    expect(described_class.evaluate_action(action: :test, description: 'test', foundations: foundations)).to be_nil
  end

  describe '.evaluate_action' do
    let(:mock_response) do
      content = <<~TEXT
        REASONING: This action demonstrates care for others and promotes fairness. It strengthens the foundational values of justice and compassion.
        IMPACT: care=0.3 | fairness=0.2 | loyalty=-0.1 | authority=0.0 | sanctity=0.1 | liberty=0.15
      TEXT
      assistant_response(message: { content: content })
    end

    before do
      allow(Legion::LLM).to receive(:chat).and_return(mock_response)
    end

    it 'reports a provider failure once without resubmitting the prompt' do
      failure = Legion::LLM::LLMError.new('provider unavailable')
      expect(Legion::LLM).to receive(:chat).once.and_raise(failure)
      expect(described_class).to receive(:handle_exception).once.with(equal(failure), level: :warn, operation: :evaluate_action)
      expect(described_class.evaluate_action(action: :test, description: 'test', foundations: foundations)).to be_nil
    end

    it 'does not swallow errors in the inference invocation' do
      allow(Legion::LLM).to receive(:chat).and_raise(ArgumentError, 'bad input')
      expect { described_class.evaluate_action(action: :test, description: 'test', foundations: foundations) }.to raise_error(ArgumentError, 'bad input')
    end

    it 'returns reasoning and foundation_impacts' do
      result = enhancer.evaluate_action(
        action:      :help_stranger,
        description: 'Helping someone in need',
        foundations: foundations
      )
      expect(result).to be_a(Hash)
      expect(result[:reasoning]).to be_a(String)
      expect(result[:reasoning]).not_to be_empty
      expect(result[:foundation_impacts]).to be_a(Hash)
    end

    it 'ignores invalid foundation names and nonnumeric impact values' do
      text = "REASONING: Test\nIMPACT: care=bad | unknown=0.5 | fairness=5 | liberty=-8"
      allow(Legion::LLM).to receive(:chat).and_return(assistant_response(message: { content: text }))
      result = enhancer.evaluate_action(action: :test, description: 'test', foundations: foundations)
      expect(result[:foundation_impacts]).to eq(fairness: 1.0, liberty: -1.0)
    end

    it 'parses all foundation impacts' do
      result = enhancer.evaluate_action(
        action:      :help_stranger,
        description: 'Helping someone in need',
        foundations: foundations
      )
      expect(result[:foundation_impacts].keys).to include(:care, :fairness, :loyalty)
    end

    it 'clamps foundation impact values to -1.0..1.0' do
      result = enhancer.evaluate_action(
        action:      :help_stranger,
        description: 'Helping someone in need',
        foundations: foundations
      )
      result[:foundation_impacts].each_value do |val|
        expect(val).to be_between(-1.0, 1.0)
      end
    end

    context 'when LLM raises an error' do
      before do
        allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'API unavailable')
      end

      it 'reports the evaluation error and returns nil' do
        expect(enhancer).to receive(:handle_exception).once.with(an_instance_of(IOError), level: :warn, operation: :evaluate_action)
        result = enhancer.evaluate_action(
          action:      :help_stranger,
          description: 'test',
          foundations: foundations
        )
        expect(result).to be_nil
      end
    end

    context 'when response has no content' do
      before do
        allow(Legion::LLM).to receive(:chat).and_return(assistant_response(message: { content: nil }))
      end

      it 'returns nil' do
        result = enhancer.evaluate_action(
          action:      :test,
          description: 'test',
          foundations: foundations
        )
        expect(result).to be_nil
      end
    end

    context 'when response has malformed IMPACT line' do
      before do
        bad_response = assistant_response(message: { content: 'REASONING: some text only, no IMPACT line' })
        allow(Legion::LLM).to receive(:chat).and_return(bad_response)
      end

      it 'returns nil' do
        result = enhancer.evaluate_action(action: :test, description: 'test', foundations: foundations)
        expect(result).to be_nil
      end
    end

    context 'when the inference host returns a message envelope' do
      let(:native_response) do
        content = <<~TEXT
          REASONING: Native dispatch evaluated this action as broadly positive.
          IMPACT: care=0.4 | fairness=0.3 | loyalty=0.1 | authority=0.0 | sanctity=0.2 | liberty=0.1
        TEXT
        Legion::LLM::Inference::Response.build(request_id: 'request', conversation_id: 'thread', stop: { reason: :stop_sequence },
                                               message: { role: :assistant, content: content })
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'sends the user prompt and system instructions once with registered tools available' do
        expect(Legion::LLM).to receive(:chat).once do |**arguments|
          expect(arguments).to include(
            message: a_string_including('Helping someone in need'), system: described_class::SYSTEM_PROMPT,
            caller: { extension: 'lex-agentic-social', mode: :moral_reasoning }, debate: false
          )
          expect(arguments).not_to have_key(:tools)
          expect(arguments).not_to have_key(:tool_choice)
          native_response
        end
        enhancer.evaluate_action(
          action:      :help_stranger,
          description: 'Helping someone in need',
          foundations: foundations
        )
      end

      it 'calls Legion::LLM.chat with caller metadata' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(caller: { extension: 'lex-agentic-social', mode: :moral_reasoning })
        ).and_return(native_response)
        enhancer.evaluate_action(
          action:      :help_stranger,
          description: 'Helping someone in need',
          foundations: foundations
        )
      end

      it 'uses the content directly without calling ask' do
        expect(native_response).not_to respond_to(:ask)
        expect(Legion::LLM).not_to receive(:ask)
        expect(Legion::LLM).to receive(:chat).once.and_return(native_response)
        result = enhancer.evaluate_action(
          action:      :help_stranger,
          description: 'Helping someone in need',
          foundations: foundations
        )
        expect(result[:foundation_impacts]).to include(:care, :fairness)
      end
    end
  end

  describe '.resolve_dilemma' do
    let(:mock_response) do
      content = <<~TEXT
        CHOSEN: opt_a
        CONFIDENCE: 0.82
        REASONING: From a care ethics perspective, prioritizing the wellbeing of those directly affected aligns with the core principle of nurturing relationships and responding to vulnerability.
      TEXT
      assistant_response(message: { content: content })
    end

    before do
      allow(Legion::LLM).to receive(:chat).and_return(mock_response)
    end

    it 'returns chosen_option, confidence, and reasoning' do
      result = enhancer.resolve_dilemma(
        dilemma_description: 'Should the agent reveal sensitive information?',
        options:             options,
        framework:           :care
      )
      expect(result).to be_a(Hash)
      expect(result[:chosen_option]).to eq('opt_a')
      expect(result[:confidence]).to be_a(Float)
      expect(result[:reasoning]).to be_a(String)
      expect(result[:reasoning]).not_to be_empty
    end

    it 'declines a recommendation with malformed confidence' do
      text = "CHOSEN: opt_a\nCONFIDENCE: 0.8.1\nREASONING: Test"
      allow(Legion::LLM).to receive(:chat).and_return(assistant_response(message: { content: text }))
      expect(enhancer.resolve_dilemma(dilemma_description: 'Test', options: options, framework: :care)).to be_nil
    end

    it 'clamps confidence to 0.0..1.0' do
      result = enhancer.resolve_dilemma(
        dilemma_description: 'Test',
        options:             options,
        framework:           :utilitarian
      )
      expect(result[:confidence]).to be_between(0.0, 1.0)
    end

    context 'when LLM raises an error' do
      before do
        allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'timeout')
      end

      it 'reports the resolution error and returns nil' do
        expect(enhancer).to receive(:handle_exception).once.with(an_instance_of(IOError), level: :warn, operation: :resolve_dilemma)
        result = enhancer.resolve_dilemma(
          dilemma_description: 'test',
          options:             options,
          framework:           :utilitarian
        )
        expect(result).to be_nil
      end
    end

    context 'when response is malformed' do
      before do
        bad_response = assistant_response(message: { content: 'This is just some text without any format markers.' })
        allow(Legion::LLM).to receive(:chat).and_return(bad_response)
      end

      it 'returns nil' do
        result = enhancer.resolve_dilemma(
          dilemma_description: 'test',
          options:             options,
          framework:           :deontological
        )
        expect(result).to be_nil
      end
    end

    context 'when the inference host returns a message envelope' do
      let(:native_response) do
        content = <<~TEXT
          CHOSEN: opt_b
          CONFIDENCE: 0.75
          REASONING: Native dispatch selected option b based on deontological constraints.
        TEXT
        Legion::LLM::Inference::Response.build(request_id: 'request', conversation_id: 'thread', stop: { reason: :stop_sequence },
                                               message: { role: :assistant, content: content })
      end

      before do
        allow(Legion::LLM).to receive(:chat).and_return(native_response)
      end

      it 'sends the user prompt and system instructions once with registered tools available' do
        expect(Legion::LLM).to receive(:chat).once do |**arguments|
          expect(arguments).to include(
            message: a_string_including('Should the agent reveal sensitive information?'), system: described_class::SYSTEM_PROMPT,
            caller: { extension: 'lex-agentic-social', mode: :moral_reasoning }, debate: false
          )
          expect(arguments).not_to have_key(:tools)
          expect(arguments).not_to have_key(:tool_choice)
          native_response
        end
        enhancer.resolve_dilemma(
          dilemma_description: 'Should the agent reveal sensitive information?',
          options:             options,
          framework:           :deontological
        )
      end

      it 'calls Legion::LLM.chat with caller metadata' do
        expect(Legion::LLM).to receive(:chat).with(
          hash_including(caller: { extension: 'lex-agentic-social', mode: :moral_reasoning })
        ).and_return(native_response)
        enhancer.resolve_dilemma(
          dilemma_description: 'Should the agent reveal sensitive information?',
          options:             options,
          framework:           :deontological
        )
      end

      it 'uses the content directly without calling ask' do
        expect(native_response).not_to respond_to(:ask)
        expect(Legion::LLM).not_to receive(:ask)
        expect(Legion::LLM).to receive(:chat).once.and_return(native_response)
        result = enhancer.resolve_dilemma(
          dilemma_description: 'Should the agent reveal sensitive information?',
          options:             options,
          framework:           :deontological
        )
        expect(result[:chosen_option]).to eq('opt_b')
        expect(result[:confidence]).to eq(0.75)
      end
    end
  end
end
