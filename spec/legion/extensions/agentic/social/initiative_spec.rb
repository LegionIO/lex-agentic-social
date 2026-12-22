# frozen_string_literal: true

require 'spec_helper'
require 'digest/sha2'

RSpec.describe Legion::Extensions::Agentic::Social::Initiative do
  let(:now) { 1_800_000_000 }
  let(:candidate) do
    {
      id: digest(value: 'candidate'), domain: digest(value: 'domain'), confidence: 0.6, relevance: 0.8,
      evidence_count: 1, evidence_ids: [digest(value: 'evidence')], source: 'inferred', reason: 'needs_confirmation'
    }
  end

  def digest(value:, **)
    Digest::SHA256.hexdigest(value)
  end

  def evaluate(history: [], hypothesis: candidate, **overrides)
    described_class.evaluate(agent_id: 'agent-one', identity: digest(value: 'person-one'), enabled: true, now: now,
                             history: history, hypothesis: hypothesis, **overrides)
  end

  def event(name:, **changes)
    candidate.slice(:id, :domain).merge(event: name, at: now).merge(changes)
  end

  it 'only offers a decision, never a question or personal information' do
    row = candidate.merge(topic: '架构', value: '例子', cues: ['例子']).freeze
    expect(evaluate(hypothesis: row)).to eq(eligible: true, reason: :confirm, retry_at: nil)
  end

  it 'distinguishes a valid clarification from unusable evidence in the decision log' do
    logger = instance_spy(Legion::Logging::TaggedLogger)
    allow(described_class).to receive(:log).and_return(logger)
    evaluate
    evaluate(hypothesis: candidate.merge(source: 'tool'))
    expect(logger).to have_received(:debug).with(include('enabled=true history=0')).twice
    expect(logger).to have_received(:info).with(match(/eligible=true reason=confirm duration_ms=\d/))
    expect(logger).to have_received(:warn).with(include('eligible=false reason=invalid'))
    expect(logger).not_to have_received(:info).with(include(candidate[:id]))
  end

  it 'requires explicit opt-in with valid agent and owner scope' do
    expect(described_class.evaluate).to include(eligible: false, reason: :disabled)
    [false, nil, 'true', 1].each { |flag| expect(evaluate(enabled: flag)).to include(eligible: false, reason: :disabled) }
    [nil, '', 'default', 'ANONYMOUS', 'unknown'].each do |key|
      expect(evaluate(agent_id: key)).to include(eligible: false, reason: :invalid)
    end
    expect(evaluate(identity: 'human-name')).to include(eligible: false, reason: :invalid)
  end

  it 'rejects missing, untrusted, malformed and duplicate evidence' do
    invalid = [nil, {}, candidate.except(:source), candidate.except(:reason), candidate.merge(source: 'tool'),
               candidate.merge(id: 'raw topic'), candidate.merge(domain: 'raw domain'),
               candidate.merge(evidence_count: 2, evidence_ids: [digest(value: 'evidence')] * 2),
               candidate.merge(reason: 'confirmed'), candidate.merge(confidence: Float::INFINITY),
               candidate.merge(relevance: Float::NAN), candidate.merge(confidence: 2)]
    expect(invalid.map { |row| evaluate(hypothesis: row) }).to all(include(eligible: false, reason: :invalid))
  end

  it 'abstains for weak evidence, absent evidence or an unrelated topic' do
    expect(evaluate(hypothesis: candidate.merge(confidence: 0.1))).to include(eligible: false, reason: :insufficient_evidence)
    empty = candidate.merge(evidence_count: 0, evidence_ids: [])
    expect(evaluate(hypothesis: empty)).to include(eligible: false, reason: :insufficient_evidence)
    expect(evaluate(hypothesis: candidate.merge(relevance: 0.55))).to include(eligible: false, reason: :irrelevant)
  end

  it 'distinguishes one strong inference or competing assertions from a settled preference' do
    high = candidate.merge(confidence: 0.99)
    expect(evaluate(hypothesis: high)).to include(eligible: true)
    explicit = high.merge(source: 'explicit')
    expect(evaluate(hypothesis: explicit)).to include(eligible: false, reason: :not_uncertain)
    expect(evaluate(hypothesis: explicit.merge(reason: 'conflicting_values'))).to include(eligible: true)
  end

  it 'asks about using a matched reference only for a still open decision on a human need' do
    row = candidate.merge(kind: 'need', source: 'explicit', confidence: 0.99, reason: 'reference_choice', supported: true, unresolved: true)
    expect(evaluate(hypothesis: row)).to eq(eligible: true, reason: :confirm, retry_at: nil)
    expect(evaluate(hypothesis: row, enabled: false)).to include(eligible: false, reason: :disabled)
    expect(evaluate(hypothesis: row, history: [event(name: 'declined')])).to include(eligible: false, reason: :declined)
    expect(evaluate(hypothesis: row, history: [event(name: 'asked')])).to include(eligible: false, reason: :recent)
    expect(evaluate(hypothesis: row.merge(relevance: 0.2))).to include(eligible: false, reason: :irrelevant)
    [{ kind: 'preference' }, { supported: false }, { unresolved: false }, { supported: 'true' }, { evidence_ids: [] }].each do |change|
      expect(evaluate(hypothesis: row.merge(change))).to include(eligible: false, reason: :invalid)
    end
    expect(evaluate(hypothesis: row.except(:evidence_ids))).to include(eligible: false, reason: :invalid)
  end

  it 'does not infer re-enablement from engagement, time or an earlier enable event' do
    rows = [{ event: 'withdrawn', at: 100 }, { event: :re_enabled, at: 99 }, event(name: 'asked', at: 101)]
    expect(evaluate(history: rows)).to eq(eligible: false, reason: :withdrawn, retry_at: nil)
    expect(evaluate(history: rows + [{ event: :re_enabled, at: 100 }])).to include(eligible: false)
    expect(evaluate(history: rows + [{ event: :re_enabled, at: 102 }])).to include(eligible: true)
    expect(evaluate(history: rows + [{ event: :re_enabled, at: 102 }], enabled: false)).to include(eligible: false)
  end

  it 'vetoes refused topics even after the hypothesis ID or language changes' do
    %w[declined unwanted].each do |name|
      rows = [event(name: name, at: 1, id: digest(value: 'different hypothesis'))]
      expect(evaluate(history: rows)).to eq(eligible: false, reason: :declined, retry_at: nil)
    end
  end

  it 'applies the longest relevant deadline independently of input order' do
    day = 86_400
    %w[dismissed corrected].each do |name|
      rows = [event(name: name, at: now - day, id: digest(value: 'other')), event(name: 'asked')]
      deadline = now + (day * 29)
      decision = { eligible: false, reason: name.to_sym, retry_at: deadline }
      expect(evaluate(history: rows)).to eq(decision)
      expect(evaluate(history: rows.reverse)).to eq(decision)
      expect(evaluate(history: rows, now: deadline)).to include(eligible: true)
    end
  end

  it 'spaces exposures by person and by topic, with no cross-call singleton state' do
    unrelated = event(name: 'asked', domain: digest(value: 'other domain'), id: digest(value: 'other'))
    expect(evaluate(history: [unrelated])).to eq(eligible: false, reason: :recent, retry_at: now + 86_400)
    expect(evaluate(history: [event(name: :asked)])).to eq(eligible: false, reason: :recent, retry_at: now + 604_800)
    expect(evaluate(identity: digest(value: 'other person'))).to include(eligible: true)
    expect(evaluate(agent_id: 'agent-two')).to include(eligible: true)
  end

  it 'applies partial settings without relaxing explicit opt-in, withdrawal or refusal' do
    policy = { min_relevance: 0.7, min_evidence: 2, min_confidence: 0.5, settled_confidence: 0.7,
               cooldown_days: { unrelated: 2, asked: 3, dismissed: 5 } }
    Legion::Settings.with_overlay(extensions: { agentic: { social: { initiative: policy } } }) do
      row = candidate.merge(relevance: 0.7, evidence_count: 2, evidence_ids: [digest(value: 'one'), digest(value: 'two')])
      expect(evaluate).to include(reason: :insufficient_evidence)
      expect(evaluate(hypothesis: row, enabled: false)).to include(reason: :disabled)
      expect(evaluate(hypothesis: row, history: [{ event: 'withdrawn', at: 0 }])).to include(reason: :withdrawn)
      expect(evaluate(hypothesis: row, history: [event(name: 'unwanted')])).to include(reason: :declined)
      expect(evaluate(hypothesis: row.merge(confidence: 0.4))).to include(reason: :insufficient_evidence)
      expect(evaluate(hypothesis: row.merge(confidence: 0.7))).to include(reason: :not_uncertain)
      expect(evaluate(hypothesis: row)).to include(eligible: true)
      unrelated = event(name: 'asked', domain: digest(value: 'other domain'), id: digest(value: 'other'))
      expect(evaluate(hypothesis: row, history: [unrelated])).to include(retry_at: now + (2 * 86_400))
      expect(evaluate(hypothesis: row, history: [event(name: 'asked')])).to include(retry_at: now + (3 * 86_400))
      expect(evaluate(hypothesis: row, history: [event(name: 'dismissed')])).to include(reason: :dismissed, retry_at: now + (5 * 86_400))
      expect(evaluate(hypothesis: row, history: [event(name: 'corrected')])).to include(reason: :corrected, retry_at: now + (30 * 86_400))
    end
  end

  it 'can disable exceptions to the settled confidence ceiling' do
    policy = { confirm_single_inference: false, confirm_conflicts: false }
    Legion::Settings.with_overlay(extensions: { agentic: { social: { initiative: policy } } }) do
      high = candidate.merge(confidence: 0.99)
      expect(evaluate(hypothesis: high)).to include(reason: :not_uncertain)
      expect(evaluate(hypothesis: high.merge(reason: 'conflicting_values'))).to include(reason: :not_uncertain)
    end
  end

  it 'rejects future, oversized and foreign history instead of discarding inconvenient restrictions' do
    limit = Legion::Extensions::Agentic::Social::Initiative::MAX_HISTORY
    invalid = [nil, [nil], [event(name: :asked, at: now + 1)], [event(name: 'unrecognized')], [event(name: 'asked', domain: nil)],
               [event(name: 'asked', identity: digest(value: 'other person'))], [event(name: 'asked')] * (limit + 1)]
    expect(invalid.map { |rows| evaluate(history: rows) }).to all(include(eligible: false, reason: :invalid))
  end
end
