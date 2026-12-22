# frozen_string_literal: true

require 'legion/extensions/agentic/social/conflict/actors/stale_check'

RSpec.describe Legion::Extensions::Agentic::Social::Conflict::Actor::StaleCheck do
  subject(:actor) { described_class.new }

  describe '#runner_class' do
    it { expect(actor.runner_class).to eq Legion::Extensions::Agentic::Social::Conflict::Runners::Conflict }
  end

  describe '#runner_function' do
    it { expect(actor.runner_function).to eq 'check_stale_conflicts' }
  end

  describe '#time' do
    it { expect(actor.time).to eq 3600 }

    it 'reads the live scheduling interval independently of the stale timeout' do
      Legion::Settings.with_overlay(extensions: { agentic: { social: { conflict: { stale_check_interval_seconds: 30 } } } }) do
        expect(actor.time).to eq(30)
        expect(Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds]).to eq(86_400)
      end
      expect(actor.time).to eq(3600)
    end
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
