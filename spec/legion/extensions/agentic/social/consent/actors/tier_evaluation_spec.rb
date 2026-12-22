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
    logger = instance_spy(Legion::Logging::TaggedLogger)
    allow(actor).to receive(:log).and_return(logger)
    eligible_domain(domain: 'sample')
    expect { actor.skip_or_run { client.evaluate_and_apply_tiers } }.not_to(change { client.consent_status(domain: 'sample') })
    expect(logger).to have_received(:debug).with(include('skipped reason=disabled'))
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
