# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Governance::Runners::ShadowAi do
  let(:host) { Object.new.extend(described_class) }

  describe '#scan_unregistered_extensions' do
    let(:registry) { class_double('Legion::Data::Model::ExtensionRegistry').as_stubbed_const }

    before do
      specs = %w[lex-registered lex-other normal].map { |name| double(name: name) }
      allow(Bundler).to receive(:load).and_return(double(specs: specs))
      allow(host).to receive(:data_connected?).and_return(true)
    end

    it 'queries names from the shared registry model' do
      expect(registry).to receive(:select_map).with(:name).and_return(['lex-registered'])
      expect(host.scan_unregistered_extensions).to eq(installed: 2, registered: 1, unregistered: ['lex-other'])
    end

    it 'does not claim extensions are unregistered while disconnected' do
      allow(host).to receive(:data_connected?).and_return(false)
      expect(host.scan_unregistered_extensions).to include(source: :unavailable, unregistered: [])
    end

    it 'reports registry failures without returning database messages' do
      failure = Sequel::Error.new('storage unavailable')
      allow(registry).to receive(:select_map).and_raise(failure)
      expect(host).to receive(:handle_exception).with(failure, level: :warn, operation: :scan_unregistered_extensions)
      expect(host.scan_unregistered_extensions).to include(scan_failed: true, error: :registry_unavailable)
    end

    it 'surfaces mistakes in the registry call' do
      allow(registry).to receive(:select_map).and_raise(ArgumentError, 'bad column')
      expect { host.scan_unregistered_extensions }.to raise_error(ArgumentError, 'bad column')
    end
  end

  describe '#check_llm_bypass_indicators' do
    it 'detects a direct key when the native registry has no adapters' do
      expect(Legion::LLM::Call::Registry).to receive(:available).and_return([])
      allow(ENV).to receive(:key?).and_call_original
      allow(ENV).to receive(:key?).with('OPENAI_API_KEY').and_return(false)
      allow(ENV).to receive(:key?).with('ANTHROPIC_API_KEY').and_return(true)
      expect(host.check_llm_bypass_indicators).to eq(indicators: [:direct_anthropic_key], bypassed: true)
    end

    it 'detects direct API key when provider not enabled' do
      allow(ENV).to receive(:key?).and_call_original
      allow(ENV).to receive(:key?).with('OPENAI_API_KEY').and_return(true)
      allow(ENV).to receive(:key?).with('ANTHROPIC_API_KEY').and_return(false)
      allow(Legion::LLM::Call::Registry).to receive(:available).and_return([])
      result = host.check_llm_bypass_indicators
      expect(result[:bypassed]).to be true
      expect(result[:indicators]).to include(:direct_openai_key)
    end

    it 'returns clean when no bypass indicators' do
      allow(ENV).to receive(:key?).with('OPENAI_API_KEY').and_return(false)
      allow(ENV).to receive(:key?).with('ANTHROPIC_API_KEY').and_return(false)
      result = host.check_llm_bypass_indicators
      expect(result[:bypassed]).to be false
      expect(result[:indicators]).to be_empty
    end

    it 'does not flag when provider is enabled' do
      allow(ENV).to receive(:key?).and_call_original
      allow(ENV).to receive(:key?).with('OPENAI_API_KEY').and_return(true)
      allow(ENV).to receive(:key?).with('ANTHROPIC_API_KEY').and_return(false)
      allow(Legion::LLM::Call::Registry).to receive(:available).and_return([:openai])
      result = host.check_llm_bypass_indicators
      expect(result[:bypassed]).to be false
    end
  end

  describe '#check_airb_compliance' do
    it 'keeps unknown approval status separate from a compliant result' do
      allow(host).to receive(:data_connected?).and_return(true)
      stub_const('Legion::Data::Model::DigitalWorker', double(columns: %i[worker_id risk_tier]))
      expect(host.check_airb_compliance).to include(checked: 0, source: :unavailable)
    end

    it 'finds active high-risk workers without approval on a schema providing the status' do
      allow(host).to receive(:data_connected?).and_return(true)
      model = double(columns: %i[worker_id risk_tier airb_status])
      stub_const('Legion::Data::Model::DigitalWorker', model)
      records = [double(risk_tier: 'critical', airb_status: 'pending', worker_id: 'pending'),
                 double(risk_tier: 'high', airb_status: 'approved'), double(risk_tier: 'low')]
      expect(model).to receive(:where).with(lifecycle_state: 'active').and_return(double(all: records))
      expect(host.check_airb_compliance).to eq(checked: 3, compliant: 2, non_compliant: ['pending'])
    end

    it 'returns unavailable when data is disconnected' do
      result = host.check_airb_compliance
      expect(result[:source]).to eq(:unavailable)
    end

    it 'includes a reason field when unavailable' do
      result = host.check_airb_compliance
      expect(result).to have_key(:reason)
      expect(result[:reason]).to be_a(String)
      expect(result[:reason]).not_to be_empty
    end

    it 'logs a debug message when data is disconnected' do
      logger = double('log').as_null_object
      allow(host).to receive(:log).and_return(logger)
      host.check_airb_compliance
      expect(logger).to have_received(:debug)
        .with(a_string_including('AIRB compliance check unavailable'))
    end
  end

  describe '#full_scan' do
    it 'exposes the full scan to the scheduled runner without manual dispatch' do
      actor = Legion::Extensions::Agentic::Social::Governance::Actor::ShadowAiScan.allocate
      expect(actor.runner_class).to eq(described_class)
      expect(actor.function).to eq(:full_scan)
      expect(actor.runner_class).to respond_to(actor.function)
    end

    it 'returns combined results' do
      allow(host).to receive(:scan_unregistered_extensions).and_return(
        { installed: 5, registered: 5, unregistered: [] }
      )
      allow(host).to receive(:check_llm_bypass_indicators).and_return(
        { indicators: [], bypassed: false }
      )
      allow(host).to receive(:check_airb_compliance).and_return(
        { checked: 0, source: :unavailable }
      )

      result = host.full_scan
      expect(result[:issues_found]).to be_falsey
      expect(result[:extensions][:installed]).to eq(5)
    end

    it 'treats extension scan failure as an issue' do
      allow(host).to receive(:scan_unregistered_extensions).and_return(
        { installed: 0, registered: 0, unregistered: [], scan_failed: true, error: 'Gemfile not found' }
      )
      allow(host).to receive(:check_llm_bypass_indicators).and_return(
        { indicators: [], bypassed: false }
      )
      allow(host).to receive(:check_airb_compliance).and_return(
        { checked: 0, source: :unavailable }
      )

      result = host.full_scan
      expect(result[:issues_found]).to be true
    end
  end
end
