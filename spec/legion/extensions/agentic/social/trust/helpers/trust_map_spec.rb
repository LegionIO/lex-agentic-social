# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Trust::Helpers::TrustMap do
  subject(:map) { described_class.new }

  let(:agent_id) { 'agent-001' }

  describe '#initialize' do
    it 'starts with an empty entries hash' do
      expect(map.entries).to eq({})
    end
  end

  describe '#entry' do
    it 'returns nil for an unknown agent' do
      expect(map.entry(agent_id: agent_id)).to be_nil
    end

    it 'returns nil for a known agent in a different domain' do
      map.ensure_entry(agent_id: agent_id, domain: :code)
      expect(map.entry(agent_id: agent_id, domain: :ops)).to be_nil
    end

    it 'returns the entry after it has been created' do
      map.ensure_entry(agent_id: agent_id)
      expect(map.entry(agent_id: agent_id)).not_to be_nil
    end

    it 'retrieves an entry for the correct domain' do
      map.ensure_entry(agent_id: agent_id, domain: :code)
      entry = map.entry(agent_id: agent_id, domain: :code)
      expect(entry[:domain]).to eq(:code)
    end

    it 'defaults domain to :general' do
      map.ensure_entry(agent_id: agent_id)
      entry = map.entry(agent_id: agent_id)
      expect(entry[:domain]).to eq(:general)
    end
  end

  describe '#ensure_entry' do
    it 'creates a new entry for a new agent' do
      entry = map.ensure_entry(agent_id: agent_id)
      expect(entry).not_to be_nil
    end

    it 'returns the same entry on subsequent calls' do
      first  = map.ensure_entry(agent_id: agent_id)
      second = map.ensure_entry(agent_id: agent_id)
      expect(first).to equal(second)
    end

    it 'initializes composite to NEUTRAL_TRUST' do
      entry = map.ensure_entry(agent_id: agent_id)
      expect(entry[:composite]).to eq(Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST)
    end

    it 'creates independent entries per domain' do
      general = map.ensure_entry(agent_id: agent_id, domain: :general)
      code    = map.ensure_entry(agent_id: agent_id, domain: :code)
      expect(general).not_to equal(code)
    end

    it 'creates independent entries per agent' do
      a = map.ensure_entry(agent_id: 'agent-a')
      b = map.ensure_entry(agent_id: 'agent-b')
      expect(a).not_to equal(b)
    end
  end

  describe '#record_interaction' do
    context 'with a positive interaction' do
      it 'increments interaction_count by 1' do
        map.record_interaction(agent_id: agent_id, positive: true)
        expect(map.entry(agent_id: agent_id)[:interaction_count]).to eq(1)
      end

      it 'increments positive_count by 1' do
        map.record_interaction(agent_id: agent_id, positive: true)
        expect(map.entry(agent_id: agent_id)[:positive_count]).to eq(1)
      end

      it 'does not increment negative_count' do
        map.record_interaction(agent_id: agent_id, positive: true)
        expect(map.entry(agent_id: agent_id)[:negative_count]).to eq(0)
      end

      it 'increases all dimension values above NEUTRAL_TRUST' do
        map.record_interaction(agent_id: agent_id, positive: true)
        entry = map.entry(agent_id: agent_id)
        Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.each do |dim|
          expect(entry[:dimensions][dim]).to be > Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
        end
      end

      it 'increases composite above NEUTRAL_TRUST' do
        map.record_interaction(agent_id: agent_id, positive: true)
        expect(map.entry(agent_id: agent_id)[:composite]).to be > Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
      end

      it 'sets last_interaction to a recent time' do
        before = Time.now.utc
        map.record_interaction(agent_id: agent_id, positive: true)
        expect(map.entry(agent_id: agent_id)[:last_interaction]).to be >= before
      end
    end

    context 'with a negative interaction' do
      it 'increments interaction_count by 1' do
        map.record_interaction(agent_id: agent_id, positive: false)
        expect(map.entry(agent_id: agent_id)[:interaction_count]).to eq(1)
      end

      it 'increments negative_count by 1' do
        map.record_interaction(agent_id: agent_id, positive: false)
        expect(map.entry(agent_id: agent_id)[:negative_count]).to eq(1)
      end

      it 'does not increment positive_count' do
        map.record_interaction(agent_id: agent_id, positive: false)
        expect(map.entry(agent_id: agent_id)[:positive_count]).to eq(0)
      end

      it 'decreases composite below NEUTRAL_TRUST' do
        map.record_interaction(agent_id: agent_id, positive: false)
        expect(map.entry(agent_id: agent_id)[:composite]).to be < Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
      end

      it 'applies the asymmetric penalty (penalty > reinforcement)' do
        map.record_interaction(agent_id: agent_id, positive: true)
        positive_composite = map.entry(agent_id: agent_id)[:composite]
        map2 = described_class.new
        map2.record_interaction(agent_id: agent_id, positive: false)
        negative_composite = map2.entry(agent_id: agent_id)[:composite]
        delta_positive = positive_composite - Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
        delta_negative = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST - negative_composite
        expect(delta_negative).to be > delta_positive
      end
    end

    it 'creates the entry if it does not exist' do
      map.record_interaction(agent_id: 'new-agent', positive: true)
      expect(map.entry(agent_id: 'new-agent')).not_to be_nil
    end

    it 'tracks trust separately per domain' do
      map.record_interaction(agent_id: agent_id, positive: true, domain: :code)
      map.record_interaction(agent_id: agent_id, positive: false, domain: :ops)
      expect(map.entry(agent_id: agent_id, domain: :code)[:composite]).to be > map.entry(agent_id: agent_id, domain: :ops)[:composite]
    end
  end

  describe '#reinforce_dimension' do
    it 'increases the targeted dimension' do
      map.ensure_entry(agent_id: agent_id)
      map.reinforce_dimension(agent_id: agent_id, dimension: :competence, amount: 0.2)
      entry = map.entry(agent_id: agent_id)
      expect(entry[:dimensions][:competence]).to be > Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST
    end

    it 'does not change non-targeted dimensions' do
      map.ensure_entry(agent_id: agent_id)
      map.reinforce_dimension(agent_id: agent_id, dimension: :competence, amount: 0.1)
      entry = map.entry(agent_id: agent_id)
      expect(entry[:dimensions][:reliability]).to eq(Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST)
    end

    it 'updates composite after reinforcement' do
      map.ensure_entry(agent_id: agent_id)
      original_composite = map.entry(agent_id: agent_id)[:composite]
      map.reinforce_dimension(agent_id: agent_id, dimension: :competence, amount: 0.2)
      expect(map.entry(agent_id: agent_id)[:composite]).to be > original_composite
    end

    it 'ignores an invalid dimension' do
      map.ensure_entry(agent_id: agent_id)
      original = map.entry(agent_id: agent_id)[:composite]
      map.reinforce_dimension(agent_id: agent_id, dimension: :invalid_dim)
      expect(map.entry(agent_id: agent_id)[:composite]).to eq(original)
    end

    it 'clamps dimension to 1.0 maximum' do
      map.ensure_entry(agent_id: agent_id)
      map.reinforce_dimension(agent_id: agent_id, dimension: :reliability, amount: 5.0)
      expect(map.entry(agent_id: agent_id)[:dimensions][:reliability]).to eq(1.0)
    end
  end

  describe '#decay_all' do
    it 'returns 0 when no entries exist' do
      expect(map.decay_all).to eq(0)
    end

    it 'returns the number of entries decayed' do
      map.ensure_entry(agent_id: 'agent-a')
      map.ensure_entry(agent_id: 'agent-b')
      expect(map.decay_all).to eq(2)
    end

    it 'reduces each dimension by TRUST_DECAY_RATE' do
      map.ensure_entry(agent_id: agent_id)
      map.decay_all
      entry = map.entry(agent_id: agent_id)
      Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.each do |dim|
        expected = Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::NEUTRAL_TRUST -
                   Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DECAY_RATE
        expect(entry[:dimensions][dim]).to be_within(0.0001).of(expected)
      end
    end

    it 'floors dimensions at 0.0 when trust is already near-zero' do
      map.ensure_entry(agent_id: agent_id)
      200.times { map.decay_all }
      entry = map.entry(agent_id: agent_id)
      Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_DIMENSIONS.each do |dim|
        expect(entry[:dimensions][dim]).to eq(0.0)
      end
    end

    it 'recomputes composite after decay' do
      map.ensure_entry(agent_id: agent_id)
      before = map.entry(agent_id: agent_id)[:composite]
      map.decay_all
      expect(map.entry(agent_id: agent_id)[:composite]).to be < before
    end
  end

  describe '#trusted_agents' do
    it 'returns empty array when no entries exist' do
      expect(map.trusted_agents).to be_empty
    end

    it 'returns entries with composite >= min_trust' do
      5.times { map.record_interaction(agent_id: agent_id, positive: true) }
      result = map.trusted_agents
      expect(result).not_to be_empty
      result.each do |entry|
        expect(entry[:composite]).to be >= Legion::Extensions::Agentic::Social::Trust::Helpers::TrustModel::TRUST_CONSIDER_THRESHOLD
      end
    end

    it 'excludes entries below min_trust' do
      map.record_interaction(agent_id: agent_id, positive: false)
      expect(map.trusted_agents).to be_empty
    end

    it 'filters by domain' do
      5.times { map.record_interaction(agent_id: agent_id, positive: true, domain: :code) }
      map.record_interaction(agent_id: 'other-agent', positive: true, domain: :ops)
      result = map.trusted_agents(domain: :code)
      expect(result.all? { |e| e[:domain] == :code }).to be true
    end

    it 'sorts by composite descending' do
      5.times { map.record_interaction(agent_id: 'agent-high', positive: true) }
      3.times { map.record_interaction(agent_id: 'agent-low', positive: true) }
      result = map.trusted_agents
      composites = result.map { |e| e[:composite] }
      expect(composites).to eq(composites.sort.reverse)
    end

    it 'accepts a custom min_trust threshold' do
      5.times { map.record_interaction(agent_id: agent_id, positive: true) }
      strict_result = map.trusted_agents(min_trust: 0.9)
      loose_result  = map.trusted_agents(min_trust: 0.3)
      expect(strict_result.size).to be <= loose_result.size
    end
  end

  describe '#delegatable_agents' do
    it 'requires TRUST_DELEGATE_THRESHOLD (higher than trusted_agents default)' do
      5.times { map.record_interaction(agent_id: agent_id, positive: true) }
      trusted = map.trusted_agents.size
      delegatable = map.delegatable_agents.size
      expect(delegatable).to be <= trusted
    end

    it 'returns empty array when no entries meet the delegation threshold' do
      map.record_interaction(agent_id: agent_id, positive: true)
      expect(map.delegatable_agents).to be_empty
    end
  end

  describe '#count' do
    it 'returns 0 for an empty map' do
      expect(map.count).to eq(0)
    end

    it 'counts total entries across all agents and domains' do
      map.ensure_entry(agent_id: 'a', domain: :general)
      map.ensure_entry(agent_id: 'a', domain: :code)
      map.ensure_entry(agent_id: 'b', domain: :general)
      expect(map.count).to eq(3)
    end
  end

  describe 'partner_identity keying (H0)' do
    let(:partner_x) { 'user:alice' }
    let(:partner_y) { 'user:bob' }

    it 'entries scoped to partner_x are not visible under partner_y' do
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_x)
      expect(map.entry(agent_id: agent_id, partner_identity: partner_y)).to be_nil
    end

    it 'independent entries exist per partner_identity' do
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_x)
      map.record_interaction(agent_id: agent_id, positive: false, partner_identity: partner_y)
      expect(map.entry(agent_id: agent_id, partner_identity: partner_x)[:composite]).to be >
                                                                                        map.entry(agent_id: agent_id, partner_identity: partner_y)[:composite]
    end

    it 'entries keyed without partner_identity are independent from partner-scoped entries' do
      map.record_interaction(agent_id: agent_id, positive: true)
      map.record_interaction(agent_id: agent_id, positive: false, partner_identity: partner_x)
      expect(map.entry(agent_id: agent_id)[:composite]).not_to eq(map.entry(agent_id: agent_id, partner_identity: partner_x)[:composite])
    end

    it 'count includes all partner-scoped entries' do
      map.ensure_entry(agent_id: agent_id, partner_identity: partner_x)
      map.ensure_entry(agent_id: agent_id, partner_identity: partner_y)
      expect(map.count).to eq(2)
    end

    it 'refuses to hydrate a private rating with swapped owner tags or a missing privacy marker' do
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_x)
      map.record_interaction(agent_id: agent_id, positive: false, partner_identity: partner_y)
      first = map.to_apollo_entries(partner_identity: partner_x).fetch(0)
      second = map.to_apollo_entries(partner_identity: partner_y).fetch(0)
      tampered = [second.merge(tags: first[:tags]), first.merge(access_scope: 'global'), first.merge(source_channel: 'unverified')]
      store = double('private store', query: { success: true, results: tampered })
      restored = described_class.new

      expect(restored.from_apollo(store: store, partner_identity: partner_x)).to be false
      expect(restored.count).to eq(0)
    end

    it 'preserves scoped trust across serialization without overwriting legacy or another partner' do
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_x)
      map.record_interaction(agent_id: agent_id, positive: false, partner_identity: partner_y)
      map.record_interaction(agent_id: agent_id, positive: true)
      restored = described_class.new
      deployment = map.to_apollo_entries
      alice = map.to_apollo_entries(partner_identity: partner_x)
      bob = map.to_apollo_entries(partner_identity: partner_y)
      expect(deployment.size).to eq(1)
      expect(alice.first[:tags]).not_to eq(bob.first[:tags])
      expect(alice + bob).to all(include(access_scope: 'private', source_channel: 'gaia'))
      expect(Legion::JSON.dump(alice + bob)).not_to include(partner_x)
      expect(Legion::JSON.dump(alice + bob)).not_to include(partner_y)
      persisted = double('apollo', query: { success: true, results: deployment + alice + bob })
      expect(restored.from_apollo(store: persisted)).to be true
      expect(restored.count).to eq(1)
      expect(restored.from_apollo(store: persisted, partner_identity: partner_x)).to be true
      expect(restored.entry(agent_id: agent_id, partner_identity: partner_y)).to be_nil
      expect(restored.from_apollo(store: persisted, partner_identity: partner_y)).to be true

      expect(restored.entry(agent_id: agent_id, partner_identity: partner_x)[:positive_count]).to eq(1)
      expect(restored.entry(agent_id: agent_id, partner_identity: partner_y)[:negative_count]).to eq(1)
      expect(restored.entry(agent_id: agent_id)[:positive_count]).to eq(1)
      restored.erase_partner!(identity: partner_x)
      expect(restored.entry(agent_id: agent_id, partner_identity: partner_x)).to be_nil
      expect(restored.entry(agent_id: agent_id, partner_identity: partner_y)[:negative_count]).to eq(1)
      expect(restored.entry(agent_id: agent_id)[:positive_count]).to eq(1)
    end
  end

  describe '#erase_partner!(identity:)' do
    let(:partner_x) { 'user:alice' }
    let(:partner_y) { 'user:bob' }

    before do
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_x)
      map.record_interaction(agent_id: agent_id, positive: true, partner_identity: partner_y)
      map.record_interaction(agent_id: 'other-agent', positive: true, partner_identity: partner_x)
    end

    it 'removes all entries for the given partner_identity' do
      map.erase_partner!(identity: partner_x)
      expect(map.entry(agent_id: agent_id, partner_identity: partner_x)).to be_nil
      expect(map.entry(agent_id: 'other-agent', partner_identity: partner_x)).to be_nil
    end

    it 'leaves entries for other partner identities untouched' do
      map.erase_partner!(identity: partner_x)
      expect(map.entry(agent_id: agent_id, partner_identity: partner_y)).not_to be_nil
    end

    it 'marks the map as dirty' do
      map.mark_clean!
      map.erase_partner!(identity: partner_x)
      expect(map).to be_dirty
    end

    it 'returns the count of removed entries' do
      count = map.erase_partner!(identity: partner_x)
      expect(count).to eq(2)
    end

    it 'returns 0 when no entries exist for that identity' do
      expect(map.erase_partner!(identity: 'unknown')).to eq(0)
    end
  end
end
