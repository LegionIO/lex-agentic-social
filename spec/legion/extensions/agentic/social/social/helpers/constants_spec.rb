# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Social::Helpers::Constants do
  let(:defaults) { Legion::Extensions::Agentic::Social.default_settings[:social_graph] }

  describe 'ROLES' do
    it 'contains exactly 6 roles' do
      expect(described_class::ROLES.size).to eq(6)
    end

    it 'is frozen' do
      expect(described_class::ROLES).to be_frozen
    end

    %i[leader contributor specialist observer mentor newcomer].each do |role|
      it "includes #{role}" do
        expect(described_class::ROLES).to include(role)
      end
    end
  end

  describe 'RELATIONSHIP_TYPES' do
    it 'contains exactly 5 types' do
      expect(described_class::RELATIONSHIP_TYPES.size).to eq(5)
    end

    it 'is frozen' do
      expect(described_class::RELATIONSHIP_TYPES).to be_frozen
    end
  end

  describe 'REPUTATION_DIMENSIONS' do
    it 'contains exactly 5 dimensions' do
      expect(described_class::REPUTATION_DIMENSIONS.size).to eq(5)
    end

    it 'has weights summing to 1.0' do
      total = defaults[:reputation_weights].values.sum
      expect(total).to be_within(0.001).of(1.0)
    end

    it 'has descriptions for every dimension' do
      described_class::REPUTATION_DIMENSIONS.each_value do |config|
        expect(config[:description]).to be_a(String)
        expect(config[:description]).not_to be_empty
      end
    end
  end

  describe 'STANDING_LEVELS' do
    it 'is ordered from highest to lowest threshold' do
      thresholds = defaults[:standing_thresholds].values
      expect(thresholds).to eq(thresholds.sort.reverse)
    end

    it 'has exemplary as the highest standing' do
      expect(described_class::STANDING_LEVELS.first).to eq(:exemplary)
    end
  end

  describe 'COHESION_LEVELS' do
    it 'is ordered from highest to lowest threshold' do
      thresholds = defaults[:cohesion_thresholds].values
      expect(thresholds).to eq(thresholds.sort.reverse)
    end
  end

  describe 'NORM_VIOLATIONS' do
    it 'contains exactly 5 violation types' do
      expect(described_class::NORM_VIOLATIONS.size).to eq(5)
    end

    it 'is frozen' do
      expect(described_class::NORM_VIOLATIONS).to be_frozen
    end
  end

  describe 'scalar defaults' do
    it 'has reputation_alpha between 0 and 1' do
      expect(defaults[:reputation_alpha]).to be_between(0.0, 1.0)
    end

    it 'has positive max_groups' do
      expect(defaults[:max_groups]).to be > 0
    end

    it 'bounds groups by their original capacity' do
      expect(defaults[:max_groups]).to eq(20)
    end

    it 'has positive reciprocity_window' do
      expect(defaults[:reciprocity_window]).to be > 0
    end

    it 'has a fractional cohesion penalty' do
      expect(defaults[:violation_penalty]).to eq(0.1)
    end
  end
end
