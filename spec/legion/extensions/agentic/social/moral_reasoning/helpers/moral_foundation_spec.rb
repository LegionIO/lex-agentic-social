# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::MoralFoundation do
  subject(:foundation) { described_class.new(id: :care) }

  describe '#initialize' do
    it 'sets id' do
      expect(foundation.id).to eq(:care)
    end

    it 'starts at the configured weight and sensitivity without overwriting explicit values' do
      expect(foundation.weight).to eq(0.5)
      settings = { default_weight: 0.7, default_sensitivity: 0.0 }
      Legion::Settings.with_overlay(extensions: { agentic: { social: { moral_reasoning: settings } } }) do
        expect(described_class.new(id: :care).to_h).to include(weight: 0.7, sensitivity: 0.0)
        expect(described_class.new(id: :care, weight: 0.2, sensitivity: 0.8).to_h).to include(weight: 0.2, sensitivity: 0.8)
        expect(foundation.weight).to eq(0.5)
      end
    end

    it 'clamps weight to WEIGHT_FLOOR if below floor' do
      f = described_class.new(id: :care, weight: 0.0)
      expect(f.weight).to eq(Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_FLOOR)
    end

    it 'clamps weight to WEIGHT_CEILING if above ceiling' do
      f = described_class.new(id: :care, weight: 2.0)
      expect(f.weight).to eq(Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_CEILING)
    end
  end

  describe '#reinforce' do
    it 'increases weight' do
      before = foundation.weight
      foundation.reinforce(amount: 1.0)
      expect(foundation.weight).to be > before
    end

    it 'does not exceed WEIGHT_CEILING' do
      10.times { foundation.reinforce(amount: 10.0) }
      expect(foundation.weight).to eq(Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_CEILING)
    end
  end

  describe '#weaken' do
    it 'decreases weight' do
      before = foundation.weight
      foundation.weaken(amount: 1.0)
      expect(foundation.weight).to be < before
    end

    it 'does not go below WEIGHT_FLOOR' do
      10.times { foundation.weaken(amount: 10.0) }
      expect(foundation.weight).to eq(Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_FLOOR)
    end
  end

  describe '#decay' do
    it 'decreases weight by the native decay default' do
      before = foundation.weight
      foundation.decay
      expected = (before - Legion::Extensions::Agentic::Social.settings[:moral_reasoning][:decay_rate])
                 .clamp(Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_FLOOR,
                        Legion::Extensions::Agentic::Social::MoralReasoning::Helpers::Constants::WEIGHT_CEILING)
      expect(foundation.weight).to eq(expected)
    end
  end

  it 'uses current reinforcement and decay rates for an existing foundation' do
    expect(foundation.weight).to eq(0.5)
    settings = { reinforcement_rate: 0.2, decay_rate: 0.0 }
    Legion::Settings.with_overlay(extensions: { agentic: { social: { moral_reasoning: settings } } }) do
      foundation.reinforce(amount: 0.5)
      foundation.decay
      expect(foundation.weight).to be_within(0.001).of(0.6)
      foundation.weaken(amount: 0.5)
      expect(foundation.weight).to be_within(0.001).of(0.5)
    end
  end

  describe '#to_h' do
    it 'returns a hash with id, weight, sensitivity' do
      h = foundation.to_h
      expect(h).to include(:id, :weight, :sensitivity)
      expect(h[:id]).to eq(:care)
    end
  end
end
