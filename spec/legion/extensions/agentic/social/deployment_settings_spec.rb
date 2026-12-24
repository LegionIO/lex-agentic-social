# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/consent/actors/tier_evaluation'
require 'legion/extensions/agentic/social/joint_attention/actors/decay'
require 'legion/extensions/agentic/social/mentalizing/actors/decay'
require 'legion/extensions/agentic/social/mirror/actors/resonance_decay'
require 'legion/extensions/agentic/social/mirror_system/actors/decay'
require 'legion/extensions/agentic/social/trust/actors/decay'
require 'legion/extensions/agentic/social/governance/actors/vote_timeout'

RSpec.describe 'Social deployment settings' do
  let(:social) { {} }

  around do |example|
    Legion::Settings.with_overlay(extensions: { agentic: { social: social } }) { example.run }
  end

  it 'applies partial bond settings to a live client without regressing stages' do
    client = Legion::Extensions::Agentic::Social::Attachment::Client.new
    social[:attachment] = {
      strength_weights: { frequency_score: 0.55, reciprocity_score: 0 }, strength_alpha: 0, frequency_saturation: 2,
      base_separation_tolerance: 0, separation_tolerance_growth: { forming: 3 },
      stage_thresholds: { forming: { interactions: 1, strength: 0.35 } }, style_thresholds: { avoidant_frequency: 0.6 }
    }
    first = client.update_attachment(human_observations: [{ agent_id: 'peer' }])[:models].first
    expect(first).to include(attachment_strength: 0.375, bond_stage: :forming, separation_tolerance: 3, attachment_style: :avoidant)

    social[:attachment][:stage_thresholds] = { forming: { interactions: 10 } }
    social[:attachment][:separation_tolerance_growth][:forming] = 4
    next_turn = client.update_attachment(human_observations: [{ agent_id: 'peer', direct_address: true }] * 2)[:models].first
    expect(next_turn).to include(attachment_strength: 0.375, bond_stage: :forming, separation_tolerance: 4, attachment_style: :secure)
  end

  it 'uses the active variance buckets and minimum sample count for style classification' do
    social[:attachment] = { variance_bucket_seconds: 60, style_thresholds: { anxious_frequency_variance: 0.1 } }
    client = Legion::Extensions::Agentic::Social::Attachment::Client.new
    observations = [0, 10, 90].map { |seconds| { agent_id: 'peer', observed_at: seconds } }
    expect(client.update_attachment(human_observations: observations)[:models].first[:attachment_style]).to eq(:anxious)
    social[:attachment][:variance_min_observations] = 4
    expect(client.update_attachment(human_observations: observations)[:models].first[:attachment_style]).to eq(:secure)
  end

  it 'preserves saved separation tolerance and uses stage-aware settings if missing' do
    model = Legion::Extensions::Agentic::Social::Attachment::Helpers::AttachmentModel
    social[:attachment] = { base_separation_tolerance: 6, separation_tolerance_growth: { established: 3 } }
    row = { agent_id: 'peer', bond_stage: 'established' }
    expect(model.from_h(hash: row).separation_tolerance).to eq(9)
    invalid = model.from_h(hash: row.merge(bond_stage: 'unsupported', attachment_style: 'foreign'))
    expect(invalid.to_h).to include(bond_stage: :initial, attachment_style: :secure, separation_tolerance: 6)
    expect(model.from_h(hash: row.merge(separation_tolerance: 0)).separation_tolerance).to eq(0)
  end

  it 'uses active resonance, simulation and retention settings even for an existing engine' do
    engine = Legion::Extensions::Agentic::Social::Mirror::Helpers::MirrorEngine.new
    social[:mirror] = { default_resonance: 0.25, resonance_boost: 0.2, resonance_decay: 0,
                        max_events: 2, max_simulations: 2, history_limit: 1, simulation_confidence: 0.8,
                        label_upper_bounds: { minimal: 0.3 } }
    client = Legion::Extensions::Agentic::Social::Mirror::Client.new
    first = client.observe_action(engine: engine, agent_id: 'peer', action_type: :communication, emotional_valence: 1)
    expect(first[:resonance_tier]).to eq(:minimal)
    event = engine.events.first
    expect(engine.simulate(event, trace_id: 'extra').to_h).to include(confidence: 0.8, emotional_resonance: 0.45)
    second = client.simulate_action(engine: engine, event_id: event.id, confidence: 0)
    expect(second[:simulation][:confidence]).to eq(0)
    expect(client.decay_resonances(engine: engine, agent_id: 'peer')[:resonance_after]).to eq(0.45)
    another = engine.observe(agent_id: 'new', action_type: :communication)
    engine.simulate(another)
    engine.observe(agent_id: 'last', action_type: :decision)
    expect(engine.events.map(&:agent_id)).to eq(%w[new last])
    expect(engine.simulations.size).to eq(2)
    expect(client.simulation_history(engine: engine)[:count]).to eq(1)
    expect(client.simulation_history(engine: engine, limit: 2)[:count]).to eq(2)

    social[:mirror] = { default_resonance: 0, simulation_confidence: 0, resonance_decay: 0.1 }
    expect(engine.empathic_resonance('new')).to eq(0)
    expect(engine.simulate(another).confidence).to eq(0)
    expect(engine.decay_resonance('peer')).to eq(0.35)
  end

  it 'applies the configured belief decay and bounds the retained models, desires and intentions' do
    client = Legion::Extensions::Agentic::Social::TheoryOfMind::Client.new
    social[:theory_of_mind] = {
      max_beliefs_per_agent: 1, max_desires_per_agent: 1, max_intentions_per_agent: 2, max_agent_models: 1,
      recent_actions_limit: 1, default_belief_confidence: 0.75, belief_decay_rate: 0, confidence_threshold: 0.7,
      desire_priorities: { high: 0 }, intention_confidence_levels: { certain: 0 }
    }
    client.observe_agent(agent_id: 'peer', observations: { domain: :a, belief: 'known', goal: 'rest', goal_priority: :high, action: :ask })
    client.observe_agent(agent_id: 'peer', observations: { domain: :b, belief: 'weak', confidence: 0.1, goal: 'read', action: :read })
    client.observe_agent(agent_id: 'peer', observations: { action: :wait, action_confidence: :certain })
    client.tracker.decay_all
    state = client.mental_state(agent_id: 'peer')
    expect(state[:beliefs]).to eq(a: { content: 'known', confidence: 0.75 })
    expect(state[:perspective]).to include(goals: ['read'], recent_actions: [:wait])
    expect(state[:intentions].map { |row| row[:action] }).to eq(%i[read wait])
    prediction = client.predict_behavior(agent_id: 'peer')
    expect(prediction[:predicted_action]).to eq(:read)
    social[:theory_of_mind][:belief_decay_rate] = 0.1
    client.tracker.decay_all
    expect(client.mental_state(agent_id: 'peer')[:beliefs]).to be_empty
    client.observe_agent(agent_id: 'other', observations: { action: :ask })
    expect(client.tracker.agent_models.keys).to eq(['other'])
    client.observe_agent(agent_id: 'peer', observations: { action: :read })
    expect(client.record_outcome(agent_id: 'peer', prediction_id: prediction[:prediction_id], outcome: :correct)).to have_key(:error)
  end

  it 'limits groups and reciprocity and applies reputation and cohesion settings to real signals' do
    social[:social_graph] = {
      max_groups: 1, reciprocity_window: 1, initial_reputation: 0, initial_cohesion: 0.8,
      reputation_alpha: 1, violation_penalty: 0, partner_signal: 0.9, mesh_peer_weight: 0.2,
      reputation_weights: { reliability: 0.5, competence: 0 },
      standing_thresholds: { respected: 0.45 }, cohesion_thresholds: { tight: 0.6 }
    }
    client = Legion::Extensions::Agentic::Social::Social::Client.new
    client.join_group(group_id: 'old')
    client.join_group(group_id: 'new')
    expect(client.social_status[:groups]).to eq(['new'])
    expect(client.report_violation(group_id: 'new', type: :defection, agent_id: 'peer')[:cohesion]).to eq(0.8)
    client.record_exchange(agent_id: 'peer', action: :help, direction: :given)
    client.update_social(tick_results: { mesh_interface: { peer_count: 3 } }, human_observations: [{ identity: 'peer', bond_role: :partner }])
    expect(client.agent_reputation(agent_id: 'peer')).to include(error: 'unknown agent')
    expect(client.reciprocity_status(agent_id: 'peer')).to include(given: 1, received: 0)
    client.update_reputation(agent_id: 'peer', dimension: :reliability, signal: 0.9)
    client.record_exchange(agent_id: 'peer', action: :help, direction: :received)
    expect(client.group_status(group_id: 'new')).to include(cohesion: 0.6, cohesion_level: :tight)
    expect(client.agent_reputation(agent_id: 'peer')).to include(standing: :respected, composite: 0.45)
    expect(client.reciprocity_status(agent_id: 'peer')).to include(given: 0, received: 1)
    social[:social_graph][:reputation_alpha] = 0
    client.update_reputation(agent_id: 'peer', dimension: :reliability, signal: 0)
    expect(client.agent_reputation(agent_id: 'peer')[:composite]).to eq(0.45)
  end

  [
    [Legion::Extensions::Agentic::Social::JointAttention::Actor::Decay, :joint_attention, 120],
    [Legion::Extensions::Agentic::Social::Mentalizing::Actor::Decay, :mentalizing, 300],
    [Legion::Extensions::Agentic::Social::MirrorSystem::Actor::Decay, :mirror_system, 120]
  ].each do |timer, section, default|
    describe "#{section}.decay_interval_seconds" do
      subject(:actor) { timer.allocate }

      it 'keeps the local schedule independent of mirror resonance' do
        social[:mirror] = { decay_interval_seconds: 90 }
        expect(actor.time).to eq(default)
        social[section] = { decay_interval_seconds: 17 }
        expect(actor.time).to eq(17)
        expect(Legion::Extensions::Agentic::Social::Mirror::Actor::ResonanceDecay.allocate.time).to eq(90)
        expect(actor.use_runner?).to be(false)
        expect(actor.run_now?).to be(false)
        expect(actor.runner_class.public_method_defined?(actor.runner_function)).to be(true)
      end

      it 'rejects nonpositive or noninteger intervals and malformed sections' do
        [nil, false, '17', 0, -1, 0.25, Float::INFINITY, Float::NAN].each do |value|
          social[section] = { decay_interval_seconds: value }
          expect { actor.time }.to raise_error(ArgumentError, /#{section}.decay_interval_seconds/)
        end
        social[section] = false
        expect { actor.time }.to raise_error(ArgumentError, /#{section}.decay_interval_seconds/)
      end
    end
  end

  it 'reads timer intervals from the correct section as settings change' do
    social[:governance] = { vote_sweep_interval_seconds: 20, scan_interval_seconds: 600 }
    social[:mirror] = { decay_interval_seconds: 90 }
    social[:trust] = { decay_interval_seconds: 150 }
    social[:consent] = { evaluation_interval_seconds: 7200 }
    decay = Legion::Extensions::Agentic::Social::Mirror::Actor::ResonanceDecay.allocate
    expect(decay.time).to eq(90)
    expect(Legion::Extensions::Agentic::Social::Trust::Actor::Decay.allocate.time).to eq(150)
    expect(Legion::Extensions::Agentic::Social::Consent::Actor::TierEvaluation.allocate.time).to eq(7200)
    expect(Legion::Extensions::Agentic::Social::Governance::Actor::VoteTimeout.allocate.time).to eq(20)
    expect(Legion::Extensions::Agentic::Social::Governance::Actor::ShadowAiScan.allocate.time).to eq(600)
    social[:mirror][:decay_interval_seconds] = 30
    expect(decay.time).to eq(30)
  end
end
