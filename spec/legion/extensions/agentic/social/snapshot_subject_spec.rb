# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/snapshot_subject'

RSpec.describe Legion::Extensions::Agentic::Social::SnapshotSubject do
  let(:identity) { 'partner-1' }
  let(:trust) { Legion::Extensions::Agentic::Social::Trust::Helpers::TrustMap.new }
  let(:graph) { Legion::Extensions::Agentic::Social::Social::Helpers::SocialGraph.new }
  let(:theory) { Legion::Extensions::Agentic::Social::TheoryOfMind::Helpers::MentalStateTracker.new }
  let(:attachment) { Legion::Extensions::Agentic::Social::Attachment::Client.new }
  let(:trackers) { [trust, graph, theory, attachment.send(:attachment_store)] }

  before do
    trust.record_interaction(agent_id: identity, positive: true)
    graph.update_reputation(agent_id: identity, dimension: :reliability, signal: 0.8)
    theory.update_belief(agent_id: identity, domain: :code, content: 'review', confidence: 0.9)
    attachment.update_attachment(human_observations: [{ agent_id: identity, direct_address: true }])
  end

  it 'preserves standalone peer snapshots in the absence of GAIA' do
    hide_const('Legion::Gaia')
    expect(trackers.map { |tracker| tracker.to_apollo_entries.size }).to eq([1, 1, 1, 1])
    expect(trust.to_apollo_entries.first[:tags]).to include('trust', 'trust_entry', identity)
    expect(graph.to_apollo_entries.first[:tags]).to include('social_graph', 'reputation', identity)
    expect(theory.to_apollo_entries.first).to include(access_scope: 'private')
    expect(attachment.send(:attachment_store).to_apollo_entries.first).to include(access_scope: 'private')
  end

  it 'does not pass a hash to a pre-0.12 positional lookup or expose its subjects' do
    calls = []
    registry = Module.new
    registry.define_singleton_method(:partner?) do |identity|
      calls << identity
      identity == 'partner-1'
    end
    stub_const('Legion::Gaia::BondRegistry', registry)
    expect(Legion::Gaia::BondRegistry.method(:partner?).parameters).to eq([%i[req identity]])
    expect(trackers.flat_map(&:to_apollo_entries)).to be_empty
    expect(calls).to be_empty
  end

  it 'does not treat a missing or partially initialized registry as a negative partner result' do
    stub_const('Legion::Gaia', Module.new)
    expect(trackers.flat_map(&:to_apollo_entries)).to be_empty
    stub_const('Legion::Gaia::BondRegistry', Module.new)
    expect(trackers.flat_map(&:to_apollo_entries)).to be_empty
    stub_const('Legion::Gaia::BondRegistry', Module.new do
      def self.partner?(identity:, **)
        { 'known-peer' => false }[identity]
      end
    end)
    expect(trackers.flat_map(&:to_apollo_entries)).to be_empty
  end

  it 'never publishes blocked subjects even when the current registry reports false' do
    stub_const('Legion::Gaia::BondRegistry', Module.new do
      def self.blocked?(identity:, **)
        identity == 'partner-1'
      end

      def self.partner?(identity:, **)
        identity == 'other'
      end
    end)
    expect(trackers.flat_map(&:to_apollo_entries)).to be_empty
  end

  it 'uses private digest tags for all partner trackers' do
    stub_const('Legion::Gaia::BondRegistry', Module.new do
      def self.partner?(identity:, **)
        identity == 'partner-1'
      end
    end)
    entries = trackers.flat_map(&:to_apollo_entries)
    expect(entries.size).to eq(4)
    subject = "subject:#{Digest::SHA256.hexdigest(identity)[0, 56]}"
    entries.each do |entry|
      expect(entry).to include(access_scope: 'private', source_channel: 'gaia', identity_principal_id: nil)
      expect(entry[:tags]).to include('partner', subject)
      expect(entry[:tags]).not_to include(identity)
    end
    trust.record_interaction(agent_id: 'peer', positive: true)
    expect(trust.to_apollo_entries.last[:tags]).to eq(%w[trust trust_entry peer general])
  end

  describe 'authenticated bond reflection' do
    let(:store) { double('private store') }
    let(:subject_tag) { "subject:#{Digest::SHA256.hexdigest(identity)[0, 56]}" }
    let(:agent_tag) { "a:#{Digest::SHA256.hexdigest('agent-a')[0, 62]}" }
    let(:owner) { "i:#{Digest::SHA256.hexdigest(Legion::JSON.dump(['agent-a', identity]))[0, 62]}" }
    let(:scope) { { agent_id: identity, identity: identity, identity_key: owner, agent_tag: agent_tag } }

    before do
      stub_const('Legion::Gaia', Module.new)
      allow(Legion::Gaia).to receive(:agent_id).and_return('agent-a')
      stub_const('Legion::Gaia::BondRegistry', Module.new do
        def self.blocked?(identity:, **)
          identity == 'blocked'
        end

        def self.partner?(identity:, **)
          identity == 'partner-1'
        end
      end)
      stub_const('Legion::Gaia::TrackerPersistence', Module.new)
      allow(Legion::Gaia::TrackerPersistence).to receive(:agent_tag).and_return(agent_tag)
      allow(Legion::Gaia::TrackerPersistence).to receive(:identity_tag).with(identity: identity).and_return(owner)
      allow(Legion::Gaia::TrackerPersistence).to receive(:entries_for) do |store:, tags:|
        store.gaia_entries(tags: tags).fetch(:results)
      end
      allow(attachment).to receive(:apollo_local_store).and_return(store)
      expect(store).not_to receive(:query)
    end

    it 'queries only the verified subject in its agent partition and ignores mismatched snapshots' do
      rows = [
        scope.merge(agent_tag: 'agent-b'), scope.merge(identity_key: 'other-owner'),
        scope.merge(identity: 'other'), scope.merge(agent_id: 'other'), { agent_id: identity }
      ].map { |data| { content: Legion::JSON.dump(data.merge(current_chapter: 'private', avg_gap: 1, last_interaction_at: (Time.now - 3600).iso8601)) } }
      pattern = scope.merge(avg_gap: 3600, last_interaction_at: Time.now.iso8601, consistency: 0.9)
      arc = scope.merge(current_chapter: 'developing', milestones_today: [])
      expect(store).to receive(:gaia_entries).with(
        tags: ['bond', 'communication_pattern', subject_tag, 'partner', agent_tag, owner]
      ).and_return({ success: true, results: rows + [{ content: Legion::JSON.dump(pattern) }] })
      expect(store).to receive(:gaia_entries).with(
        tags: ['bond', 'relationship_arc', subject_tag, 'partner', agent_tag, owner]
      ).and_return({ success: true, results: rows + [{ content: Legion::JSON.dump(arc) }] })
      result = attachment.reflect_on_bonds(identity: identity, agent_id: 'agent-a')
      expect(result[:bonds_reflected]).to eq(1)
      expect(result.dig(:partner_bond, :narrative)).to include('developing')
      expect(result.dig(:partner_bond, :narrative)).not_to include('private')
      expect(result.dig(:partner_bond, :absence_exceeds_pattern)).to be(false)
    end

    it 'applies attachment settings through the GAIA lookup that also supports older positional callers' do
      registry = Module.new
      registry.define_singleton_method(:blocked?) { |identity:, **| identity == 'blocked' }
      registry.define_singleton_method(:partner?) { |caller_identity = nil, identity: caller_identity, **| identity == 'partner-1' }
      stub_const('Legion::Gaia::BondRegistry', registry)
      config = { absence_gap_multiplier: 4, health_weights: { strength: 0, reciprocity: 0, consistency: 1 } }
      allow(Legion::Settings).to receive(:[]).and_call_original
      allow(Legion::Settings).to receive(:[]).with(:extensions).and_return({ agentic: { social: { attachment: config } } })
      data = scope.merge(avg_gap: 3600, last_interaction_at: (Time.now - 10_800).iso8601, consistency: 0.82)
      rows = [{ content: Legion::JSON.dump(data) }]
      expect(store).to receive(:gaia_entries).with(
        tags: ['bond', 'communication_pattern', subject_tag, 'partner', agent_tag, owner]
      ).and_return({ success: true, results: rows })
      expect(store).to receive(:gaia_entries).with(
        tags: ['bond', 'relationship_arc', subject_tag, 'partner', agent_tag, owner]
      ).and_return({ success: true, results: [] })
      result = attachment.reflect_on_bonds(identity: identity, agent_id: 'agent-a')
      expect(result[:partner_bond]).to include(health: 0.82, absence_exceeds_pattern: false)
      expect(attachment.reflect_on_bonds(identity: 'blocked')).to include(reason: :unverified_partner)
    end

    it 'refuses unowned, blocked, wrong-agent, unrelated and legacy lookups before reading' do
      expect(store).not_to receive(:gaia_entries)
      [nil, 'blocked', 'peer'].each do |person|
        expect(attachment.reflect_on_bonds(identity: person)).to include(status: :unavailable)
      end
      expect(attachment.reflect_on_bonds(identity: identity, agent_id: 'agent-b')).to include(status: :unavailable)
      registry = Module.new
      registry.define_singleton_method(:partner?) { |owner| owner == 'partner-1' }
      stub_const('Legion::Gaia::BondRegistry', registry)
      expect(attachment.reflect_on_bonds(identity: identity)).to include(status: :unavailable)
    end

    it 'cannot use an unscoped record when the owner partition has no data' do
      row = { content: Legion::JSON.dump({ agent_id: identity, current_chapter: 'private' }) }
      allow(store).to receive(:gaia_entries).and_return({ success: true, results: [row] })
      expect(attachment.reflect_on_bonds(identity: identity)).to include(status: :unavailable, reason: :unverified_snapshot)
    end

    it 'discards results if the live owner changes during the read' do
      row = { content: Legion::JSON.dump(scope.merge(current_chapter: 'private')) }
      allow(store).to receive(:gaia_entries).and_return({ success: true, results: [row] })
      allow(Legion::Gaia::TrackerPersistence).to receive(:agent_tag).and_return(agent_tag, 'agent-b')
      expect(attachment.reflect_on_bonds(identity: identity)).to include(status: :unavailable)
    end
  end

  it 'does not expose a subject through lookup failures or diagnostics' do
    stub_const('Legion::Gaia::BondRegistry', Module.new do
      def self.partner?(identity:, **)
        raise IOError, identity
      end
    end)
    expect(described_class).to receive(:handle_exception).with(
      an_instance_of(IOError), level: :warn, operation: :social_snapshot_partner, source_class: 'IOError'
    ) do |error|
      expect(error.message).not_to include(identity)
      expect(error.cause).to be_nil
    end
    expect(trust.to_apollo_entries).to be_empty
  end

  it 'propagates a broken implementation without publishing a peer entry' do
    stub_const('Legion::Gaia::BondRegistry', Module.new do
      def self.partner?(identity:, **)
        raise ArgumentError, 'broken lookup' if identity
      end
    end)
    expect { trust.to_apollo_entries }.to raise_error(ArgumentError, 'broken lookup')
  end
end
