# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/consent/actors/tier_evaluation'

RSpec.describe Legion::Extensions::Agentic::Social::Consent::Actor::TierEvaluation do
  subject(:actor) { described_class.new }

  let(:client) { Legion::Extensions::Agentic::Social::Consent::Client.new }

  def eligible_domain(domain:, **)
    policy = Legion::Extensions::Agentic::Social.settings[:consent]
    policy[:min_actions].times { client.record_action(domain: domain, success: true) }
    expect(client.evaluate_tier_change(domain: domain)).to include(recommendation: :promote)
  end

  it 'does not change an eligible tier on default discovery or a queued tick, while manual evaluation remains available' do
    eligible_domain(domain: 'sample')
    expect(actor.log).to receive(:debug).with(include('skipped reason=disabled')).and_call_original
    expect { actor.skip_or_run { client.evaluate_and_apply_tiers } }.not_to(change { client.consent_status(domain: 'sample') })
    expect(actor).not_to be_enabled
    expect(client.evaluate_and_apply_tiers).to include(applied_promotions: 1)
    expect(client.check_consent(domain: 'sample')).to include(tier: :act_notify, allowed: false)
  end

  it 'opts into the configured interval and stops accepting ticks after opt-out' do
    eligible_domain(domain: 'sample')
    policy = { evaluation_enabled: true, evaluation_interval_seconds: 120 }
    Legion::Settings.with_overlay(extensions: { agentic: { social: { consent: policy } } }) do
      expect(actor).to be_enabled
      expect(actor.time).to eq(120)
      expect(actor.run_now?).to be(false)
      actor.skip_or_run { client.evaluate_and_apply_tiers }
      expect(client.check_consent(domain: 'sample')).to include(tier: :act_notify, allowed: false)
    end

    eligible_domain(domain: 'later')
    expect(actor).not_to be_enabled
    expect { actor.skip_or_run { client.evaluate_and_apply_tiers } }.not_to(change { client.consent_status(domain: 'later') })
  end
  it 'keeps the host switch authoritative and consumes tick context' do
    described_class.enabled(false)
    begin
      Legion::Settings.with_overlay(extensions: { agentic: { social: { consent: { evaluation_enabled: true } } } }) do
        expect { described_class.enabled(trace_id: 'trace') }.not_to(change { described_class.enabled })
        expect(described_class.enabled).to be(false)
        expect(actor).not_to be_enabled
        expect(actor.skip_or_run(trace_id: 'trace') { :ran }).to be_nil
        expect(described_class.enabled).to be(false)
      end
    ensure
      described_class.remove_instance_variable(:@enabled) if described_class.instance_variable_defined?(:@enabled)
    end
  end

  it 'yields once on an enabled tick with extra context' do
    Legion::Settings.with_overlay(extensions: { agentic: { social: { consent: { evaluation_enabled: true } } } }) do
      ticks = 0
      expect(actor.skip_or_run(trace_id: 'trace') { ticks += 1 }).to eq(1)
      expect(ticks).to eq(1)
      expect(described_class.enabled).to be(true)
    end
  end

  it 'requires a literal true value to schedule evaluation' do
    [nil, false, 1, 'true'].each do |value|
      Legion::Settings.with_overlay(extensions: { agentic: { social: { consent: { evaluation_enabled: value } } } }) do
        expect(described_class.new).not_to be_enabled
      end
    end
  end

  describe '#runner_class' do
    it { expect(actor.runner_class).to eq Legion::Extensions::Agentic::Social::Consent::Runners::Consent }
  end

  describe '#runner_function' do
    it { expect(actor.runner_function).to eq 'evaluate_and_apply_tiers' }
  end

  describe '#time' do
    it { expect(actor.time).to eq 3600 }
  end

  describe '#run_now?' do
    it { expect(actor.run_now?).to be false }
  end

  describe '#use_runner?' do
    it { expect(actor.use_runner?).to be false }
  end

  describe '#check_subtask?' do
    it { expect(actor.check_subtask?).to be false }
  end

  describe '#generate_task?' do
    it { expect(actor.generate_task?).to be false }
  end
end
