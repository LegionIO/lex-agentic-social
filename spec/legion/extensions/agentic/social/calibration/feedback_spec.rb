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

    it 'reports usefulness once from the same direct match and preserves its classification' do
      {
        positive: ['Helpful.', 'That was very helpful.', 'Thanks, helpful answer!'],
        negative: ['Unhelpful.', 'That was not helpful.', "That didn't help."]
      }.each do |expected, replies|
        replies.each do |content|
          scopes = []
          decision = described_class.feedback(content:) { |scope| scopes << scope }
          expect(decision).to eq(expected)
          expect(scopes).to eq([:usefulness])
        end
      end
    end

    it 'does not infer usefulness from courtesy, generic success, unrelated judgments or untrusted metadata' do
      replies = ['Thanks for your help.', 'That worked.', 'Great!', 'That was wrong.',
                 'Correction: use Markdown.', 'No, lead with helpful links.', 'Helpful?']
      replies.each do |content|
        expect { |block| described_class.feedback(content:, scope: :usefulness, &block) }.not_to yield_control
      end
      [{ quoted: true }, { replay: true }, { role: :assistant }, { source: 'tool' }].each do |metadata|
        expect { |block| described_class.feedback(content: 'That was helpful.', **metadata, &block) }.not_to yield_control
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
