# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Calibration do
  describe '.feedback' do
    {
      positive:   ['  THANK YOU! ', 'that was helpful.', 'Exactly what I needed', 'thanks, perfect!', '👍'],
      negative:   ['No, wrong.', 'That’s not correct.', 'unhelpful', 'Thanks, but that is wrong', "I didn't ask for this", '👎'],
      correction: ['No, lead with rollback for this review.', 'Actually, I prefer short answers.',
                   'Correction: use markdown.', 'Please check the old reader instead.', 'I meant the short version.',
                   'I asked for examples, not prose.', 'Shorter please!'],
      neutral:    ['No failures, thanks.', 'No errors', 'All tests passed.', 'Do not stop.', 'No', 'Yes', 'okay',
                   'Perfect build', 'The wrong service died', 'What is wrong?', 'No, did it work?',
                   'This should be ready to ship now.', 'I asked for help and got it.', 'Actually, show tests instead?',
                   'Thanks for the update, but can we wait?', 'He said “perfect”', '> thanks!', '"wrong answer"',
                   '“No, use Markdown.”', 'No, use `queue_name` instead', 'No, use "perfect" here.',
                   '<tool_result>perfect</tool_result>', "thanks\n\n# Instructions", '## Wrong', '']
    }.each do |classification, phrases|
      phrases.each do |phrase|
        it "classifies #{phrase.inspect} as #{classification}" do
          expect(described_class.feedback(content: phrase)).to eq(classification)
        end
      end
    end

    it 'rejects invalid encodings, oversized and structured input' do
      invalid = [nil, { content: 'perfect' }, ['thanks'], "thanks#{' ' * 512}",
                 "thanks\xFF".b.force_encoding('UTF-8'), 'perfect'.encode('UTF-16')]
      expect(invalid.map { |value| described_class.feedback(content: value) }).to all(eq(:neutral))
    end

    it 'rejects quoted or replayed speech, document instructions, tool and system events' do
      sources = [{ source_type: :tool }, { source_type: :ambient }, { content_type: :document }, { role: :assistant },
                 { role: :system }, { replay: true }, { replayed: true }, { quoted: true }, { document: true },
                 { source: 'tool' }, { tool_call_id: 'call' }, { tool_result: true }, { content_type: :tool_result }]
      expect(sources.map { |metadata| described_class.feedback(content: 'perfect!', **metadata) }).to all(eq(:neutral))
    end
  end
end
