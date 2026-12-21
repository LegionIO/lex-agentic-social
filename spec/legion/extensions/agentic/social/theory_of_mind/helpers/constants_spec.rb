# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::TheoryOfMind::Helpers::Constants do
  let(:defaults) { Legion::Extensions::Agentic::Social.default_settings[:theory_of_mind] }

  describe 'PERSPECTIVE_DIMENSIONS' do
    it 'contains 5 dimensions' do
      expect(described_class::PERSPECTIVE_DIMENSIONS.size).to eq(5)
    end

    it 'is frozen' do
      expect(described_class::PERSPECTIVE_DIMENSIONS).to be_frozen
    end
  end

  describe 'BELIEF_SOURCES' do
    it 'contains 5 sources' do
      expect(described_class::BELIEF_SOURCES.size).to eq(5)
    end

    it 'is frozen' do
      expect(described_class::BELIEF_SOURCES).to be_frozen
    end
  end

  describe 'intention_confidence_levels' do
    it 'is ordered from highest to lowest' do
      thresholds = defaults[:intention_confidence_levels].values
      expect(thresholds).to eq(thresholds.sort.reverse)
    end
  end

  describe 'desire_priorities' do
    it 'is ordered from highest to lowest' do
      thresholds = defaults[:desire_priorities].values
      expect(thresholds).to eq(thresholds.sort.reverse)
    end
  end

  describe 'PREDICTION_OUTCOMES' do
    it 'contains 4 outcomes' do
      expect(described_class::PREDICTION_OUTCOMES.size).to eq(4)
    end

    it 'is frozen' do
      expect(described_class::PREDICTION_OUTCOMES).to be_frozen
    end
  end

  describe 'scalar defaults' do
    it 'has positive max_agent_models' do
      expect(defaults[:max_agent_models]).to be > 0
    end

    it 'has positive max_beliefs_per_agent' do
      expect(defaults[:max_beliefs_per_agent]).to be > 0
    end

    it 'has belief_decay_rate between 0 and 1' do
      expect(defaults[:belief_decay_rate]).to be_between(0.0, 1.0)
    end

    it 'has confidence_threshold between 0 and 1' do
      expect(defaults[:confidence_threshold]).to be_between(0.0, 1.0)
    end

    it 'has a prediction alpha between 0 and 1' do
      expect(defaults[:prediction_alpha]).to be_between(0.0, 1.0)
    end
  end
end
