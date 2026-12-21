# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Social::Mirror::Helpers::Constants do
  let(:defaults) { Legion::Extensions::Agentic::Social.default_settings[:mirror] }

  describe 'max_events' do
    it 'equals 500' do
      expect(defaults[:max_events]).to eq(500)
    end
  end

  describe 'max_simulations' do
    it 'equals 300' do
      expect(defaults[:max_simulations]).to eq(300)
    end
  end

  describe 'default_resonance' do
    it 'equals 0.5' do
      expect(defaults[:default_resonance]).to eq(0.5)
    end
  end

  describe 'resonance_boost' do
    it 'equals 0.1' do
      expect(defaults[:resonance_boost]).to eq(0.1)
    end
  end

  describe 'resonance_decay' do
    it 'equals 0.03' do
      expect(defaults[:resonance_decay]).to eq(0.03)
    end
  end

  describe 'simulation_confidence' do
    it 'equals 0.5' do
      expect(defaults[:simulation_confidence]).to eq(0.5)
    end
  end

  describe 'ACTION_TYPES' do
    it 'contains exactly 8 types' do
      expect(described_class::ACTION_TYPES.size).to eq(8)
    end

    it 'includes all expected types' do
      expected = %i[movement communication decision emotional_expression
                    creative_act analytical_task social_interaction unknown]
      expect(described_class::ACTION_TYPES).to match_array(expected)
    end

    it 'is frozen' do
      expect(described_class::ACTION_TYPES).to be_frozen
    end
  end

  describe 'RESONANCE_LABELS' do
    it 'maps low values to :minimal' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.2)).to eq(:minimal)
    end

    it 'maps high values to :deep' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 1.0)).to eq(:deep)
    end
  end

  describe 'CONFIDENCE_LABELS' do
    it 'maps low values to :uncertain' do
      expect(described_class.label_for(described_class::CONFIDENCE_LABELS, 0.2)).to eq(:uncertain)
    end

    it 'maps high values to :certain' do
      expect(described_class.label_for(described_class::CONFIDENCE_LABELS, 1.0)).to eq(:certain)
    end
  end

  describe 'EMPATHY_LABELS' do
    it 'maps low values to :detached' do
      expect(described_class.label_for(described_class::EMPATHY_LABELS, 0.2)).to eq(:detached)
    end

    it 'maps high values to :immersed' do
      expect(described_class.label_for(described_class::EMPATHY_LABELS, 1.0)).to eq(:immersed)
    end
  end

  describe '.label_for' do
    it 'returns :minimal for 0.1' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.1)).to eq(:minimal)
    end

    it 'returns :low for 0.3' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.3)).to eq(:low)
    end

    it 'returns :moderate for 0.5' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.5)).to eq(:moderate)
    end

    it 'returns :high for 0.7' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.7)).to eq(:high)
    end

    it 'returns :deep for 0.9' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 0.9)).to eq(:deep)
    end

    it 'clamps values above 1.0' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, 1.5)).to eq(:deep)
    end

    it 'clamps values below 0.0' do
      expect(described_class.label_for(described_class::RESONANCE_LABELS, -0.5)).to eq(:minimal)
    end

    it 'works with CONFIDENCE_LABELS' do
      expect(described_class.label_for(described_class::CONFIDENCE_LABELS, 0.75)).to eq(:confident)
    end

    it 'works with EMPATHY_LABELS' do
      expect(described_class.label_for(described_class::EMPATHY_LABELS, 0.65)).to eq(:resonant)
    end
  end
end
