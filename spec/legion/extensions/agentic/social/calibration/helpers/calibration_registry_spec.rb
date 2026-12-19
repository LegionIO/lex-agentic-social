# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationRegistry do
  subject(:registry) { described_class.new }

  let(:identity_x) { 'user:alice' }
  let(:identity_y) { 'user:bob' }
  let(:receipt) { { delivery_status: :returned, adjustment_ids: ['tone'] } }

  describe '#for(identity:)' do
    it 'returns a CalibrationStore instance' do
      expect(registry.for(identity: identity_x)).to be_a(
        Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore
      )
    end

    it 'returns the same instance on repeated calls for the same identity' do
      first  = registry.for(identity: identity_x)
      second = registry.for(identity: identity_x)
      expect(first).to equal(second)
    end

    it 'returns independent instances per identity' do
      x = registry.for(identity: identity_x)
      y = registry.for(identity: identity_y)
      expect(x).not_to equal(y)
    end

    it 'X reads never see Y data — weights are independent' do
      store_x = registry.for(identity: identity_x)
      store_x.record_advisory(advisory_id: 'ax', advisory_types: [:tone_adjustment], applied: receipt)
      store_x.evaluate_reaction(observation: { identity: identity_x, advisory_id: 'ax', content: 'thanks, perfect!' })
      expect(store_x.weights['tone_adjustment']).to be > 0.5

      store_y = registry.for(identity: identity_y)
      expect(store_y.weights['tone_adjustment']).to eq(0.5)
    end

    it 'Y negative reaction never moves X calibration weights (contamination guard)' do
      store_x = registry.for(identity: identity_x)
      store_x.record_advisory(advisory_id: 'ax', advisory_types: [:tone_adjustment], applied: receipt)

      store_y = registry.for(identity: identity_y)
      store_y.record_advisory(advisory_id: 'ay', advisory_types: [:tone_adjustment], applied: receipt)
      store_y.evaluate_reaction(observation: { identity: identity_y, advisory_id: 'ay', content: 'no, wrong' })
      expect(store_y.weights['tone_adjustment']).to be < 0.5
      expect(store_x.weights['tone_adjustment']).to eq(0.5)

      # X advisory meta should still be present (Y's reaction didn't consume X's advisory)
      result = store_x.evaluate_reaction(observation: { identity: identity_x, advisory_id: 'ax', content: 'thanks' })
      expect(result).not_to be_nil
    end

    it 'isolates scoped weights, tags and erasure across two agents for the same person' do
      left = registry.for(agent_id: 'left', identity: identity_x)
      right = registry.for(agent_id: 'right', identity: identity_x)
      left.record_advisory(advisory_id: 'a', advisory_types: [:tone_adjustment], applied: receipt)
      left.evaluate_reaction(observation: { agent_id: 'left', identity: identity_x, advisory_id: 'a', content: 'perfect' })
      expect(left.weights['tone_adjustment']).to be > right.weights['tone_adjustment']
      expect(left.to_apollo_entries.first[:tags]).not_to eq(right.to_apollo_entries.first[:tags])

      registry.erase_partner!(agent_id: 'right', identity: identity_x)
      expect(registry.known_identities(agent_id: 'left')).to eq([identity_x])
      expect(registry.known_identities(agent_id: 'right')).to be_empty
      expect(registry.known_identities).to be_empty
    end
  end

  describe '#erase_partner!(identity:)' do
    before do
      store = registry.for(identity: identity_x)
      store.record_advisory(advisory_id: 'ax', advisory_types: [:tone_adjustment], applied: receipt)
      store.evaluate_reaction(observation: { identity: identity_x, advisory_id: 'ax', content: 'thanks' })

      registry.for(identity: identity_y)
    end

    it 'removes the store for the given identity' do
      registry.erase_partner!(identity: identity_x)
      # A new store is created — weights reset to neutral
      new_store = registry.for(identity: identity_x)
      expect(new_store.weights['tone_adjustment']).to eq(0.5)
      expect(new_store.history).to be_empty
    end

    it 'leaves other identities untouched' do
      store_y = registry.for(identity: identity_y)
      original_y = store_y.object_id
      registry.erase_partner!(identity: identity_x)
      expect(registry.for(identity: identity_y).object_id).to eq(original_y)
    end

    it 'blocks late work holding the previous store after the registry removes it' do
      stale = registry.for(identity: identity_x)
      stale.record_advisory(advisory_id: 'late', advisory_types: [:tone_adjustment], applied: receipt)
      snapshot = stale.to_apollo_entries.first
      registry.erase_partner!(identity: identity_x)

      expect(stale.to_apollo_entries).to be_empty
      expect(stale.history).to be_empty
      expect(stale.calibration_weights.values).to all(eq(0.5))
      expect(stale.record_advisory(advisory_id: 'new', advisory_types: [:tone_adjustment], applied: receipt)).to be false
      expect(stale.evaluate_reaction(observation: { identity: identity_x, advisory_id: 'late', content: 'Perfect' })).to be_nil
      expect(stale.from_apollo(store: double('snapshot', query: { success: true, results: [snapshot] }))).to be false
    end

    it 'returns true' do
      expect(registry.erase_partner!(identity: identity_x)).to be true
    end

    it 'returns true even when identity does not exist' do
      expect(registry.erase_partner!(identity: 'unknown')).to be true
    end
  end

  describe '#known_identities' do
    it 'returns empty array when no identities registered' do
      expect(registry.known_identities).to be_empty
    end

    it 'returns registered identities' do
      registry.for(identity: identity_x)
      registry.for(identity: identity_y)
      expect(registry.known_identities).to contain_exactly(identity_x, identity_y)
    end

    it 'does not include erased identities' do
      registry.for(identity: identity_x)
      registry.erase_partner!(identity: identity_x)
      expect(registry.known_identities).not_to include(identity_x)
    end
  end

  describe 'boot-order / idempotent registration' do
    it 're-registering an already-registered identity is a no-op (no duplicate store)' do
      first = registry.for(identity: identity_x)
      second = registry.for(identity: identity_x)
      expect(first).to equal(second)
    end
  end

  describe 'fail-closed guard' do
    it 'to_apollo_entries_for returns empty array when identity not registered' do
      expect(registry.to_apollo_entries_for(identity: 'unregistered')).to eq([])
    end

    it 'to_apollo_entries_for returns entries for a registered identity' do
      registry.for(identity: identity_x)
      entries = registry.to_apollo_entries_for(identity: identity_x)
      expect(entries).to be_an(Array)
      expect(entries).not_to be_empty
    end
  end
end
