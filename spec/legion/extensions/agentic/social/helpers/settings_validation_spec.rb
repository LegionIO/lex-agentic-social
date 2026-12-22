# frozen_string_literal: true

require 'legion/extensions/agentic/social/helpers/settings_validation'

RSpec.describe Legion::Extensions::Agentic::Social::Helpers::SettingsValidation do
  let(:social) { {} }
  let(:scope) { { agent_id: 'agent', identity: 'reader' } }
  let(:store) { Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore.new(**scope) }
  let(:consent) { Legion::Extensions::Agentic::Social::Consent::Client.new }
  let(:now) { Time.utc(2026, 12, 18) }

  around do |example|
    Legion::Settings.with_overlay(extensions: { agentic: { social: social, calibration: { feedback_strength: 0.9 } },
                                                social:  { calibration: { feedback_strength: 0.8 } } }) { example.run }
  end

  def record(id:, **)
    store.record_advisory(advisory_id: id, advisory_types: [:format_adjustment],
                          applied: { delivery_status: :sent, adjustment_ids: ['one'] })
  end

  def react(id:, content: 'Perfect!', **metadata)
    store.evaluate_reaction(observation: scope.merge(advisory_id: id, content: content).merge(metadata))
  end

  it 'registers fresh extension defaults without mutating the caller overrides' do
    defaults = Legion::Extensions::Agentic::Social.default_settings
    defaults[:initiative][:cooldown_days].clear
    defaults[:calibration][:ignored_phrases] << 'Perfect!'
    expect(Legion::Extensions::Agentic::Social.settings[:initiative][:cooldown_days]).to eq(unrelated: 1, asked: 7, dismissed: 30, corrected: 30)
    expect(Legion::Extensions::Agentic::Social.settings[:calibration]).to include(feedback_strength: 0.35, ignored_phrases: [], max_advisories: 256)
    expect(social).to be_empty
  end

  it 'leaves unrelated sections and caller-owned nested settings alone across reads' do
    social[:initiative] = { cooldown_days: { asked: 4 } }
    snapshot = Legion::Extensions::Agentic::Social.settings[:initiative]
    expect(snapshot[:cooldown_days]).to include(asked: 4, dismissed: 30)
    expect(social[:initiative]).to eq(cooldown_days: { asked: 4 })
    social[:initiative][:cooldown_days][:asked] = 2
    expect(Legion::Extensions::Agentic::Social.settings[:initiative][:cooldown_days][:asked]).to eq(2)
    expect(snapshot[:cooldown_days][:asked]).to eq(4)
  end

  it 'rejects malformed or contradictory values at the section boundary' do
    {
      initiative:      [
        nil, { min_confidence: 0.9 }, { min_relevance: '0.8' }, { min_evidence: 0 }, { min_evidence: 7 },
        { confirm_conflicts: 'false' }, { cooldown_days: false }, { cooldown_days: { unrelated: 0 } }
      ],
      calibration:     [
        { max_advisories: 257 }, { history_limit: -1 }, { learning_rate: Float::NAN }, { max_feedback_bytes: 513 },
        { advisory_ttl_seconds: 0 }, { feedback_strength: 0 }, { ignored_phrases: [nil] }, { slow_latency_ratio: 0.1 },
        { baseline_rate: Float::INFINITY }, { length_ratio: Float::INFINITY }, { legacy_weights: { continuation: 1.5 } }, { suppression_threshold: -0.1 }
      ],
      conflict:        [{ stale_timeout_seconds: 0 }, { stale_check_interval_seconds: 1.5 }],
      moral_reasoning: [
        { default_weight: 0 }, { default_sensitivity: -0.1 }, { default_severity: 1.1 }, { reinforcement_rate: Float::NAN },
        { decay_rate: -1 }, { unchosen_impact: 2 }, { min_development_resolutions: 6 }, { min_advancement_resolutions: 0 },
        { advancement_severity: nil }, { max_dilemmas: 101 }, { max_principles: 51 }, { history_limit: 301 }
      ],
      consent:         [{ min_actions: 1.5 }, { approval_timeout_seconds: 259_201 }, { demotion_threshold: 0.81 }],
      trust:           [{ initial_trust: 1 }, { penalty: false }, { consider_threshold: 0.95 }],
      attachment:      [
        { absence_gap_multiplier: 0 }, { health_weights: { strength: 0.9 } }, { strength_weights: { frequency_score: 0.9 } },
        { frequency_saturation: 0 }, { variance_bucket_seconds: -1 }, { strength_alpha: 2 },
        { stage_thresholds: { forming: { interactions: 0 } } }, { style_thresholds: { avoidant_frequency: -1 } },
        { separation_tolerance_growth: { initial: -1 } }
      ],
      governance:      [
        { min_council_size: 2 }, { quorum_fraction: 0.5 }, { vote_timeout_seconds: 86_401 }, { proposal_load_limit: 1001 },
        { vote_sweep_interval_seconds: 0 }, { scan_interval_seconds: -1 }
      ],
      mirror:          [
        { max_events: 501 }, { max_simulations: 301 }, { simulation_confidence: 2 }, { resonance_decay: -1 },
        { decay_interval_seconds: 0 }, { label_upper_bounds: { moderate: 0.8 } }
      ],
      social_graph:    [
        { max_groups: 21 }, { reciprocity_window: 51 }, { reputation_weights: { integrity: 0 } },
        { standing_thresholds: { respected: 1 } }, { cohesion_thresholds: { moderate: 0.8 } }
      ],
      theory_of_mind:  [
        { prediction_history: 201 }, { prediction_alpha: Float::INFINITY }, { max_agent_models: 101 },
        { max_beliefs_per_agent: 51 }, { max_desires_per_agent: 21 }, { max_intentions_per_agent: 11 },
        { belief_decay_rate: -1 }, { intention_confidence_levels: { possible: 2 } }, { desire_priorities: nil }
      ]
    }.each do |section, invalid|
      invalid.each do |config|
        social[section] = config
        expect { described_class.public_send("#{section}!", policy: Legion::Extensions::Agentic::Social.settings[section]) }.to raise_error(ArgumentError)
      end
    end
  end

  it 'keeps the default positive, negative and neutral grades distinct' do
    %w[positive negative neutral].each { |id| record(id: id) }
    expect(react(id: 'positive')[:reaction_score]).to eq(0.675)
    expect(react(id: 'negative', content: 'Wrong')[:reaction_score]).to eq(0.325)
    expect(react(id: 'neutral', content: 'Status update')).to include(reaction_score: 0.5, deltas: [])
  end

  it 'uses configured strength, confidence and learning rate only on an eligible delivery' do
    social[:calibration] = { learning_rate: 0.5, feedback_strength: 0.1, delivered_confidence: 0.8,
                             ignored_phrases: ['perfect'], max_feedback_bytes: 10, history_limit: 1 }
    record(id: 'one')
    expect(react(id: 'one')).to include(skipped: :neutral_feedback)
    expect(react(id: 'one', content: 'That was helpful.')).to include(skipped: :neutral_feedback)
    expect(react(id: 'one', content: 'thanks', replay: true)).to include(skipped: :neutral_feedback)
    expect(react(id: 'one', content: 'thanks', identity: 'other')).to be_nil
    response = react(id: 'one', content: 'thanks')
    expect(response[:reaction_score]).to eq(0.55)
    expect(response[:deltas].first).to include(confidence: 0.8, delta: 0.02, new_weight: 0.52)
    record(id: 'two')
    expect(react(id: 'two', content: 'Wrong')[:deltas].first).to include(new_weight: 0.5)
    expect(store.history['format_adjustment'].size).to eq(1)
    expect(store.to_apollo_entries).to all(include(access_scope: 'private', source_channel: 'gaia'))
  end

  it 'preserves the suppression boundary for both keyword and older predicates' do
    constants = Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants
    social[:calibration] = { suppression_threshold: 0.35 }
    expect(constants.suppress?(score: 0.35)).to be(false)
    expect(constants.suppressed?(0.34)).to be(true)
  end

  it 'leaves a delivery available after rejecting an invalid configuration' do
    record(id: 'one')
    social[:calibration] = { delivered_confidence: 2 }
    expect { react(id: 'one') }.to raise_error(ArgumentError, /delivered_confidence/)
    expect(store.history).to be_empty
    social[:calibration].clear
    expect(react(id: 'one')).to include(feedback: :positive)
  end

  it 'honors original receipt deadlines and replay protection when the operator raises a short timeout' do
    allow(Time).to receive(:now).and_return(now)
    social[:calibration] = { max_advisories: 2, advisory_ttl_seconds: 10 }
    record(id: 'expired')
    record(id: 'consumed')
    expect(react(id: 'consumed', feedback_id: 'vote')).to include(feedback: :positive)
    social[:calibration][:advisory_ttl_seconds] = 300
    allow(Time).to receive(:now).and_return(now + 11)
    expect(react(id: 'expired')).to be_nil
    expect(record(id: 'third')).to be(false)
    social[:calibration][:max_advisories] = 3
    expect(record(id: 'consumed')).to be(false)
    expect(record(id: 'expired')).to be(false)
    expect(record(id: 'third')).to be(true)
    expect(react(id: 'third', feedback_id: 'vote')).to be_nil
    allow(Time).to receive(:now).and_return(now + 3601)
    expect(record(id: 'fourth')).to be(true)
  end

  it 'applies the configured descriptive baseline without using cadence for an agent-bound receipt' do
    social[:calibration] = { baseline_rate: 0.5 }
    store.update_baseline(latency: 10, length: 100)
    store.update_baseline(latency: 30, length: 300)
    snapshot = Legion::JSON.load(store.to_apollo_entries.first[:content])
    expect(snapshot[:baselines]).to eq(avg_latency: 20.0, avg_length: 200.0)
    record(id: 'direct')
    expect(react(id: 'direct', content: '', latency: 1, continuation: true)).to include(deltas: [])
    expect(react(id: 'direct')).to include(feedback: :positive)
  end

  it 'keeps cadence policy confined to legacy receipts and merges partial weights' do
    social[:calibration] = { baseline_rate: 0.5, fast_latency_ratio: 0.95, min_confidence: 0.75,
                             legacy_weights: { response_latency: 0.4 } }
    legacy = Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore.new
    legacy.update_baseline(latency: 10, length: nil)
    legacy.update_baseline(latency: 30, length: nil)
    legacy.record_advisory(advisory_id: 'legacy', advisory_types: [:partner_hint])
    result = legacy.evaluate_reaction(observation: { advisory_id: 'legacy', latency: 18, continuation: true })
    expect(result[:deltas].first).to include(reaction_score: 0.775, confidence: 0.75)
    record(id: 'one')
    expect(react(id: 'one', content: '', latency: 18, continuation: true)).to include(deltas: [])
  end

  it 'changes promotion recommendations without granting autonomous access' do
    social[:consent] = { min_actions: 2, cooldown_seconds: 10, promotion_threshold: 0.95 }
    allow(Time).to receive(:now).and_return(now)
    consent.apply_tier_change(domain: 'email', new_tier: :act_notify)
    2.times { consent.record_action(domain: 'email', success: true) }
    expect(consent.evaluate_tier_change(domain: 'email')).to include(recommendation: :ineligible)
    allow(Time).to receive(:now).and_return(now + 10)
    expect(consent.evaluate_and_apply_tiers).to include(approval_requests: 1, applied_promotions: 0)
    expect(consent.check_consent(domain: 'email')).to include(allowed: false, tier: :act_notify)
  end

  it 'does not extend pending approvals on reload or via an explicit sweep timeout' do
    allow(Time).to receive(:now).and_return(now)
    social[:consent] = { approval_timeout_seconds: 5 }
    %w[email events].each { |domain| consent.request_autonomous_approval(domain: domain) }
    social[:consent][:approval_timeout_seconds] = 20
    allow(Time).to receive(:now).and_return(now + 6)
    expect(consent.approve_promotion(domain: 'email', approved_by: 'admin')).to include(approved: false, error: 'approval_expired')
    expect(consent.expire_pending_approvals(timeout: 30)).to eq(expired: 1)
  end

  it 'scores and filters trust in the requested scope and honors explicit overrides' do
    social[:trust] = { initial_trust: 0.2, reinforcement: 0.2, penalty: 0.3, decay_rate: 0.1, consider_threshold: 0.45, delegate_threshold: 0.55 }
    client = Legion::Extensions::Agentic::Social::Trust::Client.new
    key = { agent_id: 'peer', partner_identity: 'reader' }
    expect(client.record_trust_interaction(**key, positive: true)[:composite]).to eq(0.4)
    expect(client.trusted_agents(partner_identity: 'reader')[:count]).to eq(0)
    expect(client.trusted_agents(partner_identity: 'reader', min_trust: 0.35)[:count]).to eq(1)
    client.record_trust_interaction(**key, positive: true)
    expect(client.delegatable_agents(partner_identity: 'reader')[:count]).to eq(1)
    expect(client.delegatable_agents[:count]).to eq(0)
    client.decay_trust
    expect(client.delegatable_agents(partner_identity: 'reader')[:count]).to eq(0)
    expect(client.record_trust_interaction(**key, positive: false)[:composite]).to be_within(0.001).of(0.2)
  end

  it 'keeps legacy trust snapshots independent of initial scoring policy' do
    social[:trust] = { initial_trust: 0.1 }
    map = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustMap.new
    row = { tags: %w[trust trust_entry], content: Legion::JSON.dump({ agent_id: 'legacy' }) }
    reader = double('reader', query: { success: true, results: [row] })
    expect(map.from_apollo(store: reader)).to be(true)
    expect(map.entry(agent_id: 'legacy')[:composite]).to eq(0.3)
    expect(map.ensure_entry(agent_id: 'new')[:composite]).to eq(0.1)
  end

  it 'keeps the length of stored calibration history unchanged on a settings-only reload' do
    %w[one two].each do |id|
      record(id: id)
      react(id: id)
    end
    social[:calibration] = { history_limit: 1 }
    entry = store.to_apollo_entries.find { |item| item[:tags].include?('history') }
    expect(Legion::JSON.load(entry[:content])[:events].size).to eq(2)
    record(id: 'three')
    react(id: 'three')
    expect(store.history['format_adjustment'].size).to eq(1)
  end

  it 'applies the prediction window and smoothing to explicit outcomes only' do
    social[:theory_of_mind] = { prediction_history: 1, prediction_alpha: 0.6 }
    client = Legion::Extensions::Agentic::Social::TheoryOfMind::Client.new
    client.observe_agent(agent_id: 'reader', observations: { action: :request_help })
    previous = client.predict_behavior(agent_id: 'reader')[:prediction_id]
    current = client.predict_behavior(agent_id: 'reader')[:prediction_id]
    expect(client.record_outcome(agent_id: 'reader', prediction_id: previous, outcome: :correct)).to have_key(:error)
    expect(client.record_outcome(agent_id: 'reader', prediction_id: current, outcome: :correct)).to include(accuracy: 0.8)
    expect(client.record_outcome(agent_id: 'reader', prediction_id: current, outcome: :correct)).to have_key(:error)
  end
end
