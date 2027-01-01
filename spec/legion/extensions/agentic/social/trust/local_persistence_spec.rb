# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'legion/data/local'

RSpec.describe Legion::Extensions::Agentic::Social::Trust::Helpers::TrustMap do
  subject(:map) { described_class.new }

  describe '#dirty?' do
    it 'starts clean' do
      expect(map.dirty?).to be false
    end

    it 'becomes dirty after record_interaction' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      expect(map.dirty?).to be true
    end

    it 'becomes dirty after reinforce_dimension' do
      map.ensure_entry(agent_id: 'agent-001')
      map.reinforce_dimension(agent_id: 'agent-001', dimension: :competence)
      expect(map.dirty?).to be true
    end

    it 'becomes dirty after decay_all with entries' do
      map.ensure_entry(agent_id: 'agent-001')
      map.decay_all
      expect(map.dirty?).to be true
    end

    it 'stays clean after decay_all with no entries' do
      map.decay_all
      expect(map.dirty?).to be false
    end

    it 'becomes clean after mark_clean!' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      map.mark_clean!
      expect(map.dirty?).to be false
    end
  end

  describe '#mark_clean!' do
    it 'returns self' do
      expect(map.mark_clean!).to eq(map)
    end

    it 'resets dirty flag' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      map.mark_clean!
      expect(map.dirty?).to be false
    end
  end

  describe '#to_apollo_entries' do
    it 'returns empty array when no entries' do
      expect(map.to_apollo_entries).to eq([])
    end

    it 'returns one entry per trust record' do
      map.record_interaction(agent_id: 'agent-a', positive: true)
      map.record_interaction(agent_id: 'agent-b', positive: false)
      expect(map.to_apollo_entries.size).to eq(2)
    end

    it 'returns separate entries for different domains of the same agent' do
      map.record_interaction(agent_id: 'agent-001', positive: true, domain: :code)
      map.record_interaction(agent_id: 'agent-001', positive: false, domain: :ops)
      expect(map.to_apollo_entries.size).to eq(2)
    end

    it 'entry content is a JSON string with agent_id' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      parsed = Legion::JSON.load(entry[:content])
      expect(parsed).to have_key(:agent_id)
      expect(parsed[:agent_id]).to eq('agent-001')
    end

    it 'entry content includes domain' do
      map.record_interaction(agent_id: 'agent-001', positive: true, domain: :code)
      entry = map.to_apollo_entries.first
      parsed = Legion::JSON.load(entry[:content])
      expect(parsed[:domain]).to eq('code')
    end

    it 'entry content includes all four dimensions' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      parsed = Legion::JSON.load(entry[:content])
      expect(parsed[:dimensions]).to have_key(:reliability)
      expect(parsed[:dimensions]).to have_key(:competence)
      expect(parsed[:dimensions]).to have_key(:integrity)
      expect(parsed[:dimensions]).to have_key(:benevolence)
    end

    it 'entry content includes composite score' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      parsed = Legion::JSON.load(entry[:content])
      expect(parsed[:composite]).to be > 0.3
    end

    it 'entry content includes interaction counts' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      parsed = Legion::JSON.load(entry[:content])
      expect(parsed[:interaction_count]).to eq(1)
      expect(parsed[:positive_count]).to eq(1)
      expect(parsed[:negative_count]).to eq(0)
    end

    it 'entry tags include trust, trust_entry, agent_id, and domain' do
      map.record_interaction(agent_id: 'agent-001', positive: true, domain: :code)
      entry = map.to_apollo_entries.first
      expect(entry[:tags]).to include('trust', 'trust_entry', 'agent-001', 'code')
    end

    it 'entry tags include partner when BondRegistry reports partner' do
      bond_registry = Module.new do
        def self.partner?(identity:, **)
          identity == 'agent-001'
        end
      end
      stub_const('Legion::Gaia::BondRegistry', bond_registry)

      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      expect(entry[:tags]).to include('partner', a_string_matching(/\Asubject:[0-9a-f]{56}\z/))
      expect(entry[:tags]).not_to include('agent-001')
      expect(entry).to include(access_scope: 'private', source_channel: 'gaia', identity_principal_id: nil)
    end

    it 'entry tags exclude partner for non-partner agents' do
      bond_registry = Module.new do
        def self.partner?(identity:, **)
          identity != 'agent-001'
        end
      end
      stub_const('Legion::Gaia::BondRegistry', bond_registry)

      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.to_apollo_entries.first
      expect(entry[:tags]).not_to include('partner')
    end
  end

  describe '#from_apollo' do
    let(:mock_store) do
      double('ApolloLocal').tap do |store|
        allow(store).to receive(:query).and_return({ success: false, results: [] })
      end
    end

    it 'returns false when store query fails or returns no results' do
      result = map.from_apollo(store: mock_store)
      expect(result).to be false
    end

    it 'skips malformed and partner-scoped rows without losing later valid peers' do
      tags = %w[trust trust_entry]
      base = { agent_id: 'untrusted', composite: 0.9, dimensions: { competence: 0.9 } }
      entries = [
        { content: Legion::JSON.dump(base), tags: tags + ['Partner:private'] },
        { content: Legion::JSON.dump(base), tags: tags, access_scope: 'PRIVATE' },
        { content: Legion::JSON.dump(base.merge(composite: 99)), tags: tags },
        { content: Legion::JSON.dump(base.merge(dimensions: { competence: {} })), tags: tags },
        { content: Legion::JSON.dump(base.merge(negative_count: -1)), tags: tags },
        { content: '{private', tags: tags },
        { content: Legion::JSON.dump(base.merge(agent_id: 'peer')), tags: tags }
      ]
      allow(mock_store).to receive(:query).and_return({ success: true, results: entries })
      expect(map).to receive(:handle_exception).with(
        an_instance_of(Legion::JSON::ParseError), level: :warn, operation: :restore_trust_entry
      ) do |error|
        expect(error.message).not_to include('private')
        expect(error.data).to be_nil
        expect(error.cause).to be_nil
        expect(error.backtrace).not_to be_empty
        expect(error.backtrace.join).not_to include('/', 'private')
      end
      expect(map.from_apollo(store: mock_store)).to be(true)
      expect(map.entry(agent_id: 'untrusted')).to be_nil
      expect(map.delegatable_agents.map { |entry| entry[:agent_id] }).to eq(['peer'])
    end

    it 'populates entries from stored JSON' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'general',
                            dimensions: { reliability: 0.6, competence: 0.5, integrity: 0.4, benevolence: 0.3 },
                            composite: 0.45, interaction_count: 3, positive_count: 3, negative_count: 0,
                            last_interaction: Time.now.utc.iso8601, created_at: Time.now.utc.iso8601
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 general] }] }
      )
      map.from_apollo(store: mock_store)
      expect(map.entry(agent_id: 'agent-001')).not_to be_nil
    end

    it 'restores domain as a symbol' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'code',
                            dimensions: { reliability: 0.3, competence: 0.3, integrity: 0.3, benevolence: 0.3 },
                            composite: 0.3, interaction_count: 0, positive_count: 0, negative_count: 0
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 code] }] }
      )
      map.from_apollo(store: mock_store)
      entry = map.entry(agent_id: 'agent-001', domain: :code)
      expect(entry).not_to be_nil
      expect(entry[:domain]).to eq(:code)
    end

    it 'restores all four dimension values' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'general',
                            dimensions: { reliability: 0.6, competence: 0.5, integrity: 0.4, benevolence: 0.3 },
                            composite: 0.45, interaction_count: 0, positive_count: 0, negative_count: 0
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 general] }] }
      )
      map.from_apollo(store: mock_store)
      entry = map.entry(agent_id: 'agent-001')
      expect(entry[:dimensions][:reliability]).to be_within(0.0001).of(0.6)
      expect(entry[:dimensions][:competence]).to be_within(0.0001).of(0.5)
      expect(entry[:dimensions][:integrity]).to be_within(0.0001).of(0.4)
      expect(entry[:dimensions][:benevolence]).to be_within(0.0001).of(0.3)
    end

    it 'restores multiple entries' do
      content_a = Legion::JSON.dump({
                                      agent_id: 'agent-a', domain: 'general',
                              dimensions: { reliability: 0.3, competence: 0.3, integrity: 0.3, benevolence: 0.3 },
                              composite: 0.3, interaction_count: 0, positive_count: 0, negative_count: 0
                                    })
      content_b = Legion::JSON.dump({
                                      agent_id: 'agent-b', domain: 'ops',
                              dimensions: { reliability: 0.3, competence: 0.3, integrity: 0.3, benevolence: 0.3 },
                              composite: 0.3, interaction_count: 0, positive_count: 0, negative_count: 0
                                    })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [
          { content: content_a, tags: %w[trust trust_entry agent-a general] },
          { content: content_b, tags: %w[trust trust_entry agent-b ops] }
        ] }
      )
      map.from_apollo(store: mock_store)
      expect(map.count).to eq(2)
    end

    it 'restores interaction counts' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'general',
                            dimensions: { reliability: 0.45, competence: 0.45, integrity: 0.45, benevolence: 0.45 },
                            composite: 0.45, interaction_count: 5, positive_count: 3, negative_count: 2
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 general] }] }
      )
      map.from_apollo(store: mock_store)
      entry = map.entry(agent_id: 'agent-001')
      expect(entry[:interaction_count]).to eq(5)
      expect(entry[:positive_count]).to eq(3)
      expect(entry[:negative_count]).to eq(2)
    end

    it 'allows normal operations on restored entries' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'general',
                            dimensions: { reliability: 0.4, competence: 0.4, integrity: 0.4, benevolence: 0.4 },
                            composite: 0.4, interaction_count: 2, positive_count: 2, negative_count: 0
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 general] }] }
      )
      map.from_apollo(store: mock_store)
      map.record_interaction(agent_id: 'agent-001', positive: true)
      entry = map.entry(agent_id: 'agent-001')
      expect(entry[:interaction_count]).to eq(3)
      expect(entry[:positive_count]).to eq(3)
    end

    it 'trusted_agents works correctly after hydration' do
      content = Legion::JSON.dump({
                                    agent_id: 'agent-001', domain: 'general',
                            dimensions: { reliability: 0.6, competence: 0.6, integrity: 0.6, benevolence: 0.6 },
                            composite: 0.6, interaction_count: 5, positive_count: 5, negative_count: 0
                                  })
      allow(mock_store).to receive(:query).and_return(
        { success: true, results: [{ content: content, tags: %w[trust trust_entry agent-001 general] }] }
      )
      map.from_apollo(store: mock_store)
      trusted = map.trusted_agents
      expect(trusted).not_to be_empty
      expect(trusted.first[:agent_id]).to eq('agent-001')
    end
  end

  describe 'round-trip via to_apollo_entries / from_apollo' do
    let(:snapshots) { Legion::Data::Model::Local::Social::Snapshot }
    let(:mock_store) { double('ApolloLocal') }

    around do |example|
      registered = Legion::Data::Local.registered_migrations.dup
      Dir.mktmpdir('social-trust-') do |directory|
        Legion::Settings.with_overlay(data: { log: false, local: { query_log: false } }) do
          Legion::Data::Local.setup(database: File.join(directory, 'snapshots.sqlite3'))
          Legion::Data::Local.register_migrations(name: :social_snapshot, path: File.expand_path('../../../../../fixtures/local/social/migrations', __dir__))
          require 'fixtures/local/social/snapshot'
          example.run
        ensure
          Legion::Data::Local.shutdown
          Legion::Data::Local.reset!
          registered.each { |name, path| Legion::Data::Local.register_migrations(name: name, path: path) }
        end
      end
    end

    before do
      allow(mock_store).to receive(:query).with(text: 'trust trust_entry', tags: %w[trust trust_entry]) do
        { success: true, results: snapshots.snapshot_rows }
      end
    end

    def persist_entries(**)
      map.to_apollo_entries.each do |entry|
        snapshots.write_snapshot(content: entry.fetch(:content), tags: Legion::JSON.dump(entry.fetch(:tags)))
      end
    end

    it 'keeps restored deployment trust out of partner-specific choices and vice versa' do
      25.times { map.record_interaction(agent_id: 'peer', positive: true) }
      map.record_interaction(agent_id: 'peer', positive: false, partner_identity: 'human')
      map.record_interaction(agent_id: 'private-peer', positive: true, partner_identity: 'human')
      persist_entries

      expect(snapshots.snapshot_count).to eq(1)
      restored = described_class.new
      expect(restored.from_apollo(store: mock_store)).to be true
      expect(restored.entry(agent_id: 'peer')[:interaction_count]).to eq(25)
      expect(restored.entry(agent_id: 'peer', partner_identity: 'human')).to be_nil
      expect(restored.trusted_agents(partner_identity: 'human')).to be_empty
      expect(restored.delegatable_agents(partner_identity: 'human')).to be_empty
      expect(restored.entry(agent_id: 'private-peer')).to be_nil
    end

    it 'retains separate keys when a legacy peer ID contains a partner delimiter' do
      map.record_interaction(agent_id: 'reader|peer', positive: true)
      map.record_interaction(agent_id: 'peer', positive: false, partner_identity: 'reader')
      map.record_interaction(agent_id: 'peer', positive: true, partner_identity: 'reader|two')

      expect(map.erase_partner!(identity: 'reader')).to eq(1)
      expect(map.entry(agent_id: 'reader|peer')[:positive_count]).to eq(1)
      expect(map.entry(agent_id: 'peer', partner_identity: 'reader|two')[:positive_count]).to eq(1)
      expect(map.to_apollo_entries.size).to eq(1)
    end

    it 'propagates the trusted scope through the runner when updating, listing and delegating' do
      client = Legion::Extensions::Agentic::Social::Trust::Client.new
      25.times { client.record_trust_interaction(agent_id: 'peer', positive: true, partner_identity: 'owner') }
      client.reinforce_trust_dimension(agent_id: 'peer', dimension: :competence, partner_identity: 'owner')

      expect(client.trust(agent_id: 'peer', partner_identity: 'owner')).to include(found: true)
      expect(client.trust(agent_id: 'peer')).to include(found: false)
      expect(client.trusted_agents(partner_identity: 'owner')[:count]).to eq(1)
      expect(client.trusted_agents(partner_identity: 'other')[:count]).to eq(0)
      expect(client.delegatable_agents(partner_identity: 'owner')[:count]).to eq(1)
      expect(client.delegatable_agents[:count]).to eq(0)
    end

    it 'does not reinterpret a stale owner-tagged trust snapshot as generic trust' do
      map.record_interaction(agent_id: 'peer', positive: true)
      entry = map.to_apollo_entries.first
      snapshots.write_snapshot(content: entry[:content], tags: Legion::JSON.dump(entry[:tags] + ['partner:one']))
      owned = Legion::JSON.load(entry[:content]).merge(partner_identity: 'two')
      snapshots.write_snapshot(content: Legion::JSON.dump(owned), tags: Legion::JSON.dump(entry[:tags]))

      restored = described_class.new
      expect(restored.from_apollo(store: mock_store)).to be false
      expect(restored.count).to be_zero
    end

    it 'preserves trust scores across serialize/deserialize' do
      5.times { map.record_interaction(agent_id: 'agent-001', positive: true) }
      composite_before = map.entry(agent_id: 'agent-001')[:composite]

      persist_entries

      map2 = described_class.new
      map2.from_apollo(store: mock_store)
      expect(map2.entry(agent_id: 'agent-001')[:composite]).to be_within(0.0001).of(composite_before)
    end

    it 'round-trips interaction counts accurately' do
      3.times { map.record_interaction(agent_id: 'agent-001', positive: true) }
      2.times { map.record_interaction(agent_id: 'agent-001', positive: false) }

      persist_entries

      map2 = described_class.new
      map2.from_apollo(store: mock_store)
      entry = map2.entry(agent_id: 'agent-001')
      expect(entry[:interaction_count]).to eq(5)
      expect(entry[:positive_count]).to eq(3)
      expect(entry[:negative_count]).to eq(2)
    end

    it 'round-trips multiple agents independently' do
      5.times { map.record_interaction(agent_id: 'agent-high', positive: true) }
      map.record_interaction(agent_id: 'agent-low', positive: false)

      persist_entries

      map2 = described_class.new
      map2.from_apollo(store: mock_store)
      expect(map2.entry(agent_id: 'agent-high')[:composite]).to be > map2.entry(agent_id: 'agent-low')[:composite]
    end

    it 'round-trips domain-scoped entries independently' do
      5.times { map.record_interaction(agent_id: 'agent-001', positive: true, domain: :code) }
      map.record_interaction(agent_id: 'agent-001', positive: false, domain: :ops)

      persist_entries

      map2 = described_class.new
      map2.from_apollo(store: mock_store)
      code_entry = map2.entry(agent_id: 'agent-001', domain: :code)
      ops_entry  = map2.entry(agent_id: 'agent-001', domain: :ops)
      expect(code_entry[:composite]).to be > ops_entry[:composite]
    end

    it 'round-trips all four dimension values' do
      map.record_interaction(agent_id: 'agent-001', positive: true)
      map.reinforce_dimension(agent_id: 'agent-001', dimension: :competence, amount: 0.2)

      persist_entries

      map2 = described_class.new
      map2.from_apollo(store: mock_store)
      original = map.entry(agent_id: 'agent-001')[:dimensions]
      restored = map2.entry(agent_id: 'agent-001')[:dimensions]
      Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.each do |dim|
        expect(restored[dim]).to be_within(0.0001).of(original[dim])
      end
    end
  end
end
