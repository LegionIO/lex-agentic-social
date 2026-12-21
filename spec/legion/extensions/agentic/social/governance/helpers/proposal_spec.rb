# frozen_string_literal: true

require 'legion/extensions/agentic/social/governance/helpers/layers'
require 'legion/extensions/agentic/social/governance/helpers/proposal'

RSpec.describe Legion::Extensions::Agentic::Social::Governance::Helpers::Proposal do
  let(:defaults) { Legion::Extensions::Agentic::Social.default_settings[:governance] }

  subject(:proposal_store) { described_class.new }

  describe 'council settings' do
    let(:policy) { { min_council_size: 5, quorum_fraction: 1.0, vote_timeout_seconds: 30, proposal_load_limit: 10 } }
    let(:proposal) { { category: :policy_change, description: 'test', proposer: 'peer' } }
    let(:start) { Time.utc(2026, 12, 21) }

    around do |example|
      Legion::Settings.with_overlay(extensions: { agentic: { social: { governance: policy } } }) { example.run }
    end

    before { allow(Time).to receive(:now).and_return(start) }

    it 'enforces the configured council minimum for the client and direct proposal store' do
      client = Legion::Extensions::Agentic::Social::Governance::Client.new
      expect(client.create_proposal(**proposal, council_size: 3)).to eq(error: :invalid_council_size)
      expect(proposal_store.create(**proposal, council_size: 2)).to be_nil
      id = client.create_proposal(**proposal).fetch(:proposal_id)
      expect(client.get_proposal(proposal_id: id)[:proposal]).to include(council_size: 5, required_votes: 5)
      expect(client.validate_action(layer: :human_deliberation)).to include(allowed: false, reason: :requires_human_approval)
    end

    it 'keeps the original quorum when settings become less restrictive' do
      id = proposal_store.create(**proposal)
      policy[:quorum_fraction] = 0.66
      4.times { |i| expect(proposal_store.vote(id, voter: "v#{i}", approve: true)).to eq(:pending) }
      expect(proposal_store.vote(id, voter: 'v4', approve: true)).to eq(:approved)
    end

    it 'rejects late votes and expires pending proposals at the initial or shorter deadline' do
      client = Legion::Extensions::Agentic::Social::Governance::Client.new
      early = client.create_proposal(**proposal).fetch(:proposal_id)
      policy[:vote_timeout_seconds] = 60
      late = client.create_proposal(**proposal).fetch(:proposal_id)
      allow(Time).to receive(:now).and_return(start + 30)
      expect(client.vote_on_proposal(proposal_id: early, voter: 'v', approve: true)).to eq(error: :timed_out)
      expect(client.get_proposal(proposal_id: early)[:proposal]).to include(status: :timed_out, votes_for: [])
      policy[:vote_timeout_seconds] = 10
      expect(client.timeout_proposals).to include(timed_out: 1, timed_out_ids: [late])
    end

    it 'restores private legacy decisions without reviving a stale open copy or accepting broken rules' do
      stub_const('Legion::Apollo::Local', Module.new)
      allow(Legion::Apollo::Local).to receive(:started?).and_return(true)
      entry = { proposal_id: 'legacy', created_at: start.iso8601, status: :open, council_size: 5, votes_for: [], votes_against: [] }
      rows = [
        { access_scope: 'private', content: Legion::JSON.dump(entry.merge(status: :approved)) },
        { access_scope: 'private', content: Legion::JSON.dump(entry) },
        { access_scope: 'global', content: Legion::JSON.dump(entry.merge(proposal_id: 'public')) },
        { access_scope: 'private', content: Legion::JSON.dump(entry.merge(proposal_id: 'broken', vote_timeout_seconds: 'no')) }
      ]
      allow(Legion::Apollo::Local).to receive(:query_by_tags).and_return({ success: true, results: rows })
      expect(proposal_store.proposals.keys).to eq(['legacy'])
      expect(proposal_store.get('legacy')[:status]).to eq(:approved)
      expect(proposal_store.open_proposals).to be_empty
    end

    it 'keeps malformed council data out of logs and allows later valid rows' do
      store = proposal_store
      stub_const('Legion::Apollo::Local', Module.new)
      allow(Legion::Apollo::Local).to receive(:started?).and_return(true)
      valid = { proposal_id: 'valid', created_at: start.iso8601, status: :open, council_size: 5, votes_for: [], votes_against: [] }
      rows = [{ access_scope: 'private', content: '{secret proposal' }, { access_scope: 'private', content: Legion::JSON.dump(valid) }]
      allow(Legion::Apollo::Local).to receive(:query_by_tags).and_return({ success: true, results: rows })
      expect(store).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :decode_proposal,
                                                       source_class: a_kind_of(String)) do |error|
        expect(error.message).not_to include('secret proposal')
        expect(error.cause).to be_nil
      end
      expect(store.load_from_apollo).to be(true)
      expect(store.proposals.keys).to eq(['valid'])
    end

    it 'round-trips two same-category decisions and keeps private, stable write keys' do
      storage = {}
      stub_const('Legion::Apollo::Local', Module.new)
      allow(Legion::Apollo::Local).to receive(:started?).and_return(true)
      allow(Legion::Apollo::Local).to receive(:query_by_tags).with(tags: %w[governance proposal], limit: 10) do
        { success: true, results: storage.values }
      end
      allow(Legion::Apollo::Local).to receive(:upsert) do |**entry|
        expect(entry).to include(access_scope: 'private', identity_principal_id: nil)
        storage[entry.fetch(:tags)] = entry
        { success: true }
      end
      first = proposal_store.create(**proposal)
      second = proposal_store.create(**proposal)
      5.times { |i| proposal_store.vote(first, voter: "v#{i}", approve: true) }
      expect(storage.size).to eq(2)
      policy[:vote_timeout_seconds] = 60
      restored = described_class.new
      expect(restored.get(first)).to include(status: :approved, required_votes: 5, vote_timeout_seconds: 30)
      expect(restored.open_proposals.map { |row| row[:proposal_id] }).to eq([second])
      allow(Time).to receive(:now).and_return(start + 31)
      expect(restored.vote(second, voter: 'late', approve: true)).to eq(:timed_out)
    end
  end

  describe '#initialize' do
    it 'starts with an empty proposals hash' do
      expect(proposal_store.proposals).to eq({})
    end
  end

  describe '#create' do
    let(:created_id) do
      proposal_store.create(category: :policy_change, description: 'Enable new policy', proposer: 'agent-1')
    end

    it 'returns a UUID string' do
      expect(created_id).to match(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/)
    end

    it 'stores the proposal under the returned ID' do
      expect(proposal_store.proposals[created_id]).not_to be_nil
    end

    it 'stores the correct category' do
      expect(proposal_store.proposals[created_id][:category]).to eq(:policy_change)
    end

    it 'stores the correct description' do
      expect(proposal_store.proposals[created_id][:description]).to eq('Enable new policy')
    end

    it 'stores the correct proposer' do
      expect(proposal_store.proposals[created_id][:proposer]).to eq('agent-1')
    end

    it 'defaults council_size to min_council_size' do
      expect(proposal_store.proposals[created_id][:council_size])
        .to eq(defaults[:min_council_size])
    end

    it 'uses the provided council_size when specified' do
      id = proposal_store.create(category: :emergency, description: 'urgent', proposer: 'agent-x', council_size: 7)
      expect(proposal_store.proposals[id][:council_size]).to eq(7)
    end

    it 'initializes with status :open' do
      expect(proposal_store.proposals[created_id][:status]).to eq(:open)
    end

    it 'initializes votes_for as empty array' do
      expect(proposal_store.proposals[created_id][:votes_for]).to eq([])
    end

    it 'initializes votes_against as empty array' do
      expect(proposal_store.proposals[created_id][:votes_against]).to eq([])
    end

    it 'sets created_at to a Time object' do
      expect(proposal_store.proposals[created_id][:created_at]).to be_a(Time)
    end

    it 'sets resolved_at to nil initially' do
      expect(proposal_store.proposals[created_id][:resolved_at]).to be_nil
    end

    it 'generates unique IDs for separate calls' do
      id1 = proposal_store.create(category: :policy_change, description: 'a', proposer: 'x')
      id2 = proposal_store.create(category: :policy_change, description: 'b', proposer: 'y')
      expect(id1).not_to eq(id2)
    end
  end

  describe '#get' do
    it 'returns the proposal hash for a valid ID' do
      id = proposal_store.create(category: :policy_change, description: 'test', proposer: 'agent-1')
      result = proposal_store.get(id)
      expect(result[:proposal_id]).to eq(id)
    end

    it 'returns nil for an unknown ID' do
      expect(proposal_store.get('nonexistent-uuid')).to be_nil
    end
  end

  describe '#open_proposals' do
    it 'returns empty array when no proposals exist' do
      expect(proposal_store.open_proposals).to eq([])
    end

    it 'returns all open proposals' do
      proposal_store.create(category: :policy_change, description: 'first', proposer: 'a1')
      proposal_store.create(category: :emergency, description: 'second', proposer: 'a2')
      expect(proposal_store.open_proposals.size).to eq(2)
    end

    it 'excludes resolved proposals' do
      id = proposal_store.create(category: :policy_change, description: 'vote me', proposer: 'a1', council_size: 3)
      proposal_store.vote(id, voter: 'v1', approve: true)
      proposal_store.vote(id, voter: 'v2', approve: true)
      expect(proposal_store.open_proposals).to be_empty
    end
  end

  describe '#vote' do
    let(:proposal_id) do
      proposal_store.create(category: :policy_change, description: 'test', proposer: 'agent-1', council_size: 3)
    end

    it 'returns nil for an unknown proposal ID' do
      expect(proposal_store.vote('no-such-id', voter: 'v1', approve: true)).to be_nil
    end

    it 'returns :already_voted when the same voter votes twice' do
      proposal_store.vote(proposal_id, voter: 'v1', approve: true)
      result = proposal_store.vote(proposal_id, voter: 'v1', approve: false)
      expect(result).to eq(:already_voted)
    end

    it 'prevents double voting even when switching approve/reject' do
      proposal_store.vote(proposal_id, voter: 'v1', approve: false)
      result = proposal_store.vote(proposal_id, voter: 'v1', approve: true)
      expect(result).to eq(:already_voted)
    end

    it 'adds approve vote to votes_for' do
      proposal_store.vote(proposal_id, voter: 'v1', approve: true)
      expect(proposal_store.proposals[proposal_id][:votes_for]).to include('v1')
    end

    it 'adds reject vote to votes_against' do
      proposal_store.vote(proposal_id, voter: 'v1', approve: false)
      expect(proposal_store.proposals[proposal_id][:votes_against]).to include('v1')
    end

    it 'returns :pending when quorum is not yet met' do
      result = proposal_store.vote(proposal_id, voter: 'v1', approve: true)
      expect(result).to eq(:pending)
    end

    context 'when quorum for approval is met' do
      it 'returns :approved and sets status' do
        proposal_store.vote(proposal_id, voter: 'v1', approve: true)
        result = proposal_store.vote(proposal_id, voter: 'v2', approve: true)
        expect(result).to eq(:approved)
        expect(proposal_store.proposals[proposal_id][:status]).to eq(:approved)
      end

      it 'sets resolved_at on approval' do
        proposal_store.vote(proposal_id, voter: 'v1', approve: true)
        proposal_store.vote(proposal_id, voter: 'v2', approve: true)
        expect(proposal_store.proposals[proposal_id][:resolved_at]).to be_a(Time)
      end
    end

    context 'when quorum for rejection is met' do
      it 'returns :rejected when enough votes against' do
        proposal_store.vote(proposal_id, voter: 'v1', approve: false)
        result = proposal_store.vote(proposal_id, voter: 'v2', approve: false)
        expect(result).to eq(:rejected)
        expect(proposal_store.proposals[proposal_id][:status]).to eq(:rejected)
      end

      it 'sets resolved_at on rejection' do
        proposal_store.vote(proposal_id, voter: 'v1', approve: false)
        proposal_store.vote(proposal_id, voter: 'v2', approve: false)
        expect(proposal_store.proposals[proposal_id][:resolved_at]).to be_a(Time)
      end

      it 'returns :rejected when all council members voted and no quorum for approval' do
        proposal_store.vote(proposal_id, voter: 'v1', approve: true)
        proposal_store.vote(proposal_id, voter: 'v2', approve: false)
        result = proposal_store.vote(proposal_id, voter: 'v3', approve: false)
        expect(result).to eq(:rejected)
      end
    end

    it 'returns nil when voting on a resolved (approved) proposal' do
      proposal_store.vote(proposal_id, voter: 'v1', approve: true)
      proposal_store.vote(proposal_id, voter: 'v2', approve: true)
      result = proposal_store.vote(proposal_id, voter: 'v3', approve: true)
      expect(result).to be_nil
    end
  end
end
