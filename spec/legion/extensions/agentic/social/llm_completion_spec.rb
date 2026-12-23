# frozen_string_literal: true

RSpec.describe 'Social inference completion' do
  before { allow(Legion::LLM).to receive(:started?).and_return(true) }

  conflict = Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer
  moral = Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::LlmEnhancer
  incomplete_reasons = [nil, :error, :content_filter, :max_tokens, :tool_use]
  cases = [
    [conflict, :suggest_resolution, { description: 'Délai', severity: :high, exchanges: [] },
     "OUTCOME: resolved\nNOTES: Both parties agreed.", 'exchange_count=0'],
    [conflict, :analyze_stale_conflict, { description: 'Délai', severity: :high, age_hours: 36, exchange_count: 2 },
     "RECOMMENDATION: retry\nANALYSIS: Discuss another date.", 'exchange_count=2'],
    [moral, :evaluate_action, { action: :review, description: 'Révision', foundations: { care: 0.5 } },
     "REASONING: Consider a review.\nIMPACT: care=0.4", 'foundation_count=1'],
    [moral, :resolve_dilemma, { dilemma_description: 'Délai', options: [{ id: 'opt_a', description: 'Monday' }], framework: :care },
     "CHOSEN: opt_a\nCONFIDENCE: 0.8\nREASONING: Allow enough time.", 'option_count=1']
  ]

  cases.each do |helper, operation, arguments, text, count|
    describe operation do
      let(:answer) do
        Legion::LLM::Inference::Response.build(
          request_id: 'request', conversation_id: 'thread', stop: { reason: :end_turn }, message: { role: :assistant, content: text }
        )
      end

      it 'marks the attempt once before chat with the actual input sizes and count' do
        marker = nil
        expect(helper.log).to(receive(:unknown).once.ordered { |message| marker = message })
        expect(Legion::LLM).to receive(:chat).once.ordered do |message:, system:, **|
          expect(message.bytesize).to be > message.length
          expect(marker).to eq("action=gaia_llm_call source=lex-agentic-social operation=#{operation} api=chat " \
                               "input_bytes=#{message.bytesize} system_bytes=#{system.bytesize} #{count}")
          answer
        end
        expect(helper.public_send(operation, **arguments)).not_to be_nil
      end

      it 'skips the marker and the chat when inference is unavailable' do
        allow(Legion::LLM).to receive(:started?).and_return(false)
        expect(helper.log).not_to receive(:unknown)
        expect(Legion::LLM).not_to receive(:chat)
        expect(helper.public_send(operation, **arguments)).to be_nil
      end

      incomplete_reasons.each do |reason|
        it "discards formatted output with stop reason #{reason.inspect}" do
          expect(Legion::LLM).to receive(:chat).once.and_return(answer.with(stop: { reason: reason }))
          expect(helper.public_send(operation, **arguments)).to be_nil
        end
      end

      it 'requires a tool-free assistant message even on a clean stop' do
        call = Legion::Extensions::Llm::Canonical::ToolCall.build(id: 'lookup', name: 'fixture', arguments: {}, source: :client)
        answers = [
          answer.with(tools: [call]),
          answer.with(message: { role: :user, content: text }),
          answer.with(message: { role: :assistant, content: text + "\xFF".b.force_encoding('UTF-8') })
        ]
        answers.each do |candidate|
          allow(Legion::LLM).to receive(:chat).and_return(candidate)
          expect(helper.public_send(operation, **arguments)).to be_nil
        end
      end
    end
  end
end
