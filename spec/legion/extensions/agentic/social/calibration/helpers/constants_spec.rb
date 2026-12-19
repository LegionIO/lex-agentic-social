# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants do
  describe 'ADVISORY_TYPES' do
    it 'defines five advisory types' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::ADVISORY_TYPES.size).to eq(5)
    end

    it 'contains expected types' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::ADVISORY_TYPES).to include(:tone_adjustment, :verbosity_adjustment)
    end
  end

  describe '.advisory_type?' do
    it 'returns true for valid types' do
      expect(described_class.advisory_type?(type: :tone_adjustment)).to be true
    end

    it 'returns false for invalid types' do
      expect(described_class.advisory_type?(type: :bogus)).to be false
    end

    it 'accepts string conversion' do
      expect(described_class.advisory_type?(type: 'partner_hint')).to be true
    end
  end

  describe '.suppressed?' do
    it 'returns true below threshold' do
      expect(described_class.suppressed?(0.3)).to be true
    end

    it 'returns false at or above threshold' do
      expect(described_class.suppressed?(0.4)).to be false
      expect(described_class.suppressed?(0.7)).to be false
    end
  end

  describe 'feedback boundaries' do
    it 'keeps explicit feedback strength in the unit interval' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::FEEDBACK_STRENGTH).to be_between(0.0, 1.0)
    end

    it 'provides no tags for automatic promotion of partner data' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::PROMOTABLE_TAGS).to be_empty
    end
  end

  describe 'TAG constants' do
    it 'has correct weights tags' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::WEIGHTS_TAGS).to eq(%w[bond calibration weights])
    end

    it 'has correct history tag prefix' do
      expect(Legion::Extensions::Agentic::Social::Calibration::Helpers::Constants::HISTORY_TAG_PREFIX).to eq(%w[bond calibration history])
    end
  end
end
