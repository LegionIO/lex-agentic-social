# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe Legion::Extensions::Agentic::Social::Consent::Helpers::ConsentMap do
  let(:domains) { Legion::Data::Model::Local::Social::ConsentDomain }
  let(:migrations) { Legion::Data::Local.registered_migrations.fetch(:consent) }

  around do |example|
    registered = Legion::Data::Local.registered_migrations.dup
    Dir.mktmpdir('social-consent-') do |directory|
      @first_store = File.join(directory, 'first.sqlite3')
      @second_store = File.join(directory, 'second.sqlite3')
      Legion::Settings.with_overlay(data: { log: false, local: { query_log: false } }) do
        Legion::Data::Local.setup(database: @first_store)
        Legion::Data::Local.register_migrations(name: :consent, path: migrations)
        require 'legion/extensions/agentic/social/consent/models/consent_domain'
        example.run
      ensure
        Legion::Data::Local.shutdown
        Legion::Data::Local.reset!
        registered.each { |name, path| Legion::Data::Local.register_migrations(name: name, path: path) }
      end
    end
  end

  it 'never treats a restored deployment consent tier or its action counts as private calibration evidence' do
    domains.write_domain(domain_key: 'format_adjustment', tier: 'autonomous', success_count: 50, total_actions: 50)
    expect(described_class.new.tier(domain: 'format_adjustment')).to eq(:autonomous)

    client = Legion::Extensions::Agentic::Social::Calibration::Client.new
    private_state = client.calibration_stats(agent_id: 'agent-a', identity: 'human-a')
    expect(private_state[:weights].values.uniq).to eq([0.5])
    expect(private_state[:history_counts]).to be_empty
    expect(domains.domain_count).to eq(1)
  end

  describe 'save_to_local' do
    it 'writes domain state to the database' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      map.record_outcome(domain: 'email', success: true)
      map.save_to_local

      row = domains.domain_record(domain_key: 'email')
      expect(row).not_to be_nil
      expect(row[:domain_key]).to eq('email')
      expect(row[:tier]).to eq('consult')
      expect(row[:success_count]).to eq(2)
      expect(row[:total_actions]).to eq(2)
    end

    it 'reports acknowledged partial writes and retries by the same domain identifiers' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      map.record_outcome(domain: 'calendar', success: false)
      allow(domains).to receive(:write_domain).and_wrap_original do |original, **row|
        raise Sequel::DatabaseError, 'synthetic unavailable' if row[:domain_key] == 'calendar'

        original.call(**row)
      end
      expect(map).to receive(:handle_exception).with(
        an_instance_of(Sequel::Error), level: :error, operation: :save_consent, source_class: 'Sequel::DatabaseError',
        acknowledged_domains: 1, attempted_domains: 2
      )
      expect(map.save_to_local).to be false
      expect(domains.domain_record(domain_key: 'email')[:success_count]).to eq(1)
      allow(domains).to receive(:write_domain).and_call_original
      map.save_to_local
      expect(domains.domain_count).to eq(2)
      expect(domains.domain_record(domain_key: 'email')[:success_count]).to eq(1)
    end

    it 'updates an existing row on second save' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      map.save_to_local

      map.record_outcome(domain: 'email', success: false)
      map.save_to_local

      rows = domains.domain_rows(domain_key: 'email')
      expect(rows.size).to eq(1)
      expect(rows.first[:failure_count]).to eq(1)
      expect(rows.first[:total_actions]).to eq(2)
    end

    it 'serializes tier as a string' do
      map = described_class.new
      map.change_tier(domain: 'scheduling', tier: :autonomous)
      map.save_to_local

      row = domains.domain_record(domain_key: 'scheduling')
      expect(row[:tier]).to eq('autonomous')
    end

    it 'serializes history as JSON' do
      map = described_class.new
      map.change_tier(domain: 'scheduling', tier: :autonomous)
      map.save_to_local

      row = domains.domain_record(domain_key: 'scheduling')
      parsed = Legion::JSON.load(row[:history])
      expect(parsed).to be_an(Array)
      expect(parsed.first[:from]).to eq('consult')
      expect(parsed.first[:to]).to eq('autonomous')
    end

    it 'persists multiple domains' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      map.record_outcome(domain: 'calendar', success: false)
      map.save_to_local

      expect(domains.domain_count).to eq(2)
    end
  end

  describe 'load_from_local' do
    it 'restores domain state from the database' do
      domains.write_domain(
        domain_key:    'email',
        tier:          'act_notify',
        success_count: 5,
        failure_count: 1,
        total_actions: 6,
        history:       '[]'
      )

      map = described_class.new
      expect(map.tier(domain: 'email')).to eq(:act_notify)
      expect(map.domains['email'][:success_count]).to eq(5)
      expect(map.domains['email'][:total_actions]).to eq(6)
    end

    it 'keeps previously stored history when only the retention setting changes' do
      map = described_class.new
      map.change_tier(domain: 'calendar', tier: :act_notify)
      map.change_tier(domain: 'calendar', tier: :human_only)
      original = domains.domain_record(domain_key: 'calendar')
      Legion::Settings.with_overlay(extensions: { agentic: { social: { consent: { history_limit: 1 } } } }) do
        restored = described_class.new
        expect(restored.tier(domain: 'calendar')).to eq(:human_only)
        expect(restored.domains['calendar'][:history].size).to eq(2)
        expect(domains.domain_record(domain_key: 'calendar')).to eq(original)
        restored.change_tier(domain: 'calendar', tier: :consult)
        expect(restored.domains['calendar'][:history]).to match([include(from: :human_only, to: :consult)])
      end
    end

    it 'restores pending fields with default nil values' do
      domains.write_domain(
        domain_key:    'email',
        tier:          'consult',
        success_count: 1,
        failure_count: 0,
        total_actions: 1,
        history:       '[]'
      )

      map = described_class.new
      expect(map.pending?(domain: 'email')).to be false
      expect(map.domains['email']).to include(
        pending_tier:         nil,
        pending_since:        nil,
        pending_requested_by: nil
      )
    end

    it 'restores history as an array of hashes with symbol keys' do
      history_json = Legion::JSON.dump([{ 'from' => 'consult', 'to' => 'act_notify', 'at' => Time.now.utc.to_s }])
      domains.write_domain(
        domain_key:    'scheduling',
        tier:          'act_notify',
        success_count: 10,
        failure_count: 0,
        total_actions: 10,
        history:       history_json
      )

      map = described_class.new
      history = map.domains['scheduling'][:history]
      expect(history).to be_an(Array)
      expect(history.first[:from]).to eq(:consult)
      expect(history.first[:to]).to eq(:act_notify)
    end

    it 'preserves the saved tier when its historical detail is unreadable' do
      domains.write_domain(domain_key: 'calendar', tier: 'human_only', history: '{private history')
      expect_any_instance_of(described_class).to receive(:handle_exception).with(
        an_instance_of(Legion::JSON::ParseError), level: :warn, operation: :decode_consent_history
      ) do |_map, error|
        expect(error.data).to be_nil
        expect(error.cause).to be_nil
        expect(error.backtrace).not_to be_empty
        expect(error.backtrace.join).not_to include('/', 'private history')
      end
      state = described_class.new
      expect(state.tier(domain: 'calendar')).to eq(:human_only)
      expect(state.domains['calendar'][:history]).to eq([])
    end

    it 'handles empty history JSON gracefully' do
      domains.write_domain(
        domain_key:    'empty_history',
        tier:          'consult',
        success_count: 0,
        failure_count: 0,
        total_actions: 0,
        history:       '[]'
      )

      map = described_class.new
      expect(map.domains['empty_history'][:history]).to eq([])
    end
  end

  describe 'round-trip persistence' do
    it 'keeps a second local store isolated when the connection changes' do
      described_class.new.change_tier(domain: 'email', tier: :human_only)
      Legion::Data::Local.shutdown
      Legion::Data::Local.setup(database: @second_store)
      second = described_class.new
      expect(second.domains).to be_empty
      second.change_tier(domain: 'email', tier: :act_notify)
      expect(described_class.new.tier(domain: 'email')).to eq(:act_notify)
      Legion::Data::Local.shutdown
      Legion::Data::Local.setup(database: @first_store)
      expect(domains.domain_record(domain_key: 'email')[:tier]).to eq('human_only')
    end

    it 'does not overwrite a newer consent decision when another domain changes' do
      first = described_class.new
      first.record_outcome(domain: 'email', success: true)
      second = described_class.new
      first.change_tier(domain: 'email', tier: :human_only)
      second.record_outcome(domain: 'calendar', success: true)
      expect(described_class.new.tier(domain: 'email')).to eq(:human_only)
    end

    it 'saves and restores earned tier' do
      # First instance: build history and promote
      map1 = described_class.new
      15.times { map1.record_outcome(domain: 'tasks', success: true) }
      map1.change_tier(domain: 'tasks', tier: :act_notify)
      map1.save_to_local

      # Second instance: loads from DB
      map2 = described_class.new
      expect(map2.tier(domain: 'tasks')).to eq(:act_notify)
      expect(map2.domains['tasks'][:success_count]).to eq(15)
      expect(map2.domains['tasks'][:total_actions]).to eq(15)
    end

    it 'round-trips multiple domains independently' do
      map1 = described_class.new
      map1.change_tier(domain: 'email', tier: :autonomous)
      map1.record_outcome(domain: 'calendar', success: true)
      map1.record_outcome(domain: 'calendar', success: false)
      map1.save_to_local

      map2 = described_class.new
      expect(map2.tier(domain: 'email')).to eq(:autonomous)
      expect(map2.tier(domain: 'calendar')).to eq(:consult)
      expect(map2.domains['calendar'][:success_count]).to eq(1)
      expect(map2.domains['calendar'][:failure_count]).to eq(1)
    end
  end

  describe 'graceful no-op when Legion::Data::Local is unavailable' do
    before do
      allow(Legion::Data::Local).to receive(:connected?).and_return(false)
      expect(Legion::Data::Local).not_to receive(:connection)
    end

    it 'save_to_local does nothing without raising' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      expect { map.save_to_local }.not_to raise_error
    end

    it 'load_from_local does nothing without raising (no DB loaded at init)' do
      expect { described_class.new }.not_to raise_error
    end

    it 'starts with default in-memory state' do
      map = described_class.new
      expect(map.tier(domain: 'email')).to eq(:consult)
    end
  end

  describe 'graceful no-op when Legion::Data::Local is defined but not connected' do
    before do
      allow(Legion::Data::Local).to receive(:connected?).and_return(false)
    end

    it 'save_to_local does nothing without raising' do
      map = described_class.new
      map.record_outcome(domain: 'email', success: true)
      expect { map.save_to_local }.not_to raise_error
    end

    it 'initialize completes without raising' do
      expect { described_class.new }.not_to raise_error
    end

    it 'starts with default in-memory state' do
      map = described_class.new
      expect(map.tier(domain: 'email')).to eq(:consult)
    end
  end
end
