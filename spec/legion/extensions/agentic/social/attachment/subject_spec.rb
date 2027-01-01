# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/attachment'

RSpec.describe Legion::Extensions::Agentic::Social::Attachment::Subject do
  let(:client) { Legion::Extensions::Agentic::Social::Attachment::Client.new }
  let(:scope) { Digest::SHA256.hexdigest('owner, generation and project') }
  let(:identity) { 'verified-counterpart' }
  let(:agent) { 'installation-one' }
  let(:subject_data) { described_class.new(agent_id: agent, identity: identity, scope: scope) }
  let(:binding_args) { { agent_id: agent, identity: identity, subject: subject_data } }
  let(:event_id) { Digest::SHA256.hexdigest('accepted input') }
  let(:first) { client.update_attachment(**binding_args, event_id: event_id, channel_id: :api) }
  let(:snapshot) { Legion::JSON.load(Legion::JSON.dump(first.fetch(:snapshot))) }
  let(:legacy_snapshot) { snapshot.merge(subject: Digest::SHA256.hexdigest(Legion::JSON.pretty_generate([agent, identity, scope]))) }

  it 'reads real compact and pretty snapshots and advances with a deterministic tag' do
    %i[generate pretty_generate].each do |encoder|
      saved = Legion::JSON.load(Legion::JSON.public_send(encoder, legacy_snapshot))
      restarted = described_class.new(agent_id: agent, identity: identity, scope: scope)
      expect(restarted.restore(snapshot: saved).interaction_count).to eq(1)
      updated = restarted.accept(snapshot: saved, event_id: 'a' * 64, channel_id: :api, direct_address: false)
      expect(updated.dig(:snapshot, :subject)).to eq(Digest::SHA256.hexdigest(Legion::JSON.generate([agent, identity, scope])))
      expect(updated.dig(:snapshot, :model, :interaction_count)).to eq(2)
      expect(saved).to eq(legacy_snapshot)
    end
  end

  it 'preserves unknown subject state when refusing an update' do
    unknown = legacy_snapshot.merge(subject: 'f' * 64)
    original = Legion::JSON.generate(unknown)
    expect(client.update_attachment(**binding_args, snapshot: unknown, event_id: 'a' * 64)).to include(success: false, reason: :invalid_snapshot)
    expect(Legion::JSON.generate(unknown)).to eq(original)
  end

  it 'reconstructs exactly one contact on a new host without unofficial lookups or raw subjects' do
    expect(first).to include(success: true, agents_updated: 1)
    expect([identity, agent].none? { |value| Legion::JSON.dump(snapshot).include?(value) }).to be(true)
    expect(subject_data.inspect).not_to include(identity)
    expect(subject_data.restore(snapshot: snapshot).agent_id).to eq(identity)
    restarted = Legion::Extensions::Agentic::Social::Attachment::Client.new
    expect(restarted).not_to receive(:apollo_local_store)
    reflected = restarted.reflect_on_bonds(**binding_args, snapshot: snapshot)
    expect(reflected).to include(success: true, bonds_reflected: 1)
    expect(reflected[:partner_bond]).to include(interaction_count: 1, absence_exceeds_pattern: false)
    expect(restarted.update_attachment(**binding_args, snapshot: snapshot, event_id: event_id)).to include(agents_updated: 0)
    updated = restarted.update_attachment(**binding_args, snapshot: snapshot, event_id: Digest::SHA256.hexdigest('another input'))
    expect(updated.dig(:snapshot, :model, :interaction_count)).to eq(2)
    expect(snapshot.dig(:model, :interaction_count)).to eq(1)
    expect(client.attachment_stats[:bonds_tracked]).to eq(0)
  end

  it 'cannot recover a subject by posting raw fields or swapping person, installation or context' do
    expect(client).not_to receive(:apollo_local_store)
    [{ identity: 'other' }, { agent_id: 'another' }, { subject: { scope: scope } }].each do |forged|
      args = binding_args.merge(forged)
      expect(client.reflect_on_bonds(**args, snapshot: snapshot)).to include(success: false)
      expect(client.update_attachment(**args, snapshot: snapshot, event_id: event_id)).to include(agents_updated: 0)
    end
    [{ identity: 'other' }, { agent_id: 'another' }, { scope: Digest::SHA256.hexdigest('other generation') }].each do |fields|
      subject = described_class.new(**binding_args.except(:subject), scope: scope, **fields)
      [snapshot, legacy_snapshot].each { |saved| expect(subject.restore(snapshot: saved)).to be_nil }
    end
  end

  it 'rejects extra payload, malformed fields and nonfinite strengths' do
    [{ note: 'private' }, { last_event: nil }, { model: snapshot[:model].merge(interaction_count: 0) },
     { model: snapshot[:model].merge(attachment_strength: Float::NAN) },
     { model: snapshot[:model].merge(attachment_style: 'other') }].each do |corruption|
      expect(subject_data.restore(snapshot: snapshot.merge(corruption))).to be_nil
    end
  end

  it 'distinguishes an invalid event digest from an invalid snapshot' do
    expect(client.update_attachment(**binding_args, event_id: 'not-a-digest')).to include(
      success: false, agents_updated: 0, reason: :invalid_event_id
    )
    corrupted = snapshot.merge(model: snapshot[:model].merge(attachment_strength: Float::NAN))
    expect(client.update_attachment(**binding_args, snapshot: corrupted, event_id: event_id)).to include(
      success: false, agents_updated: 0, reason: :invalid_snapshot
    )
  end

  it 'raises the attachment validation error on a zero saturation restore' do
    Legion::Settings.with_overlay(extensions: { agentic: { social: { attachment: { frequency_saturation: 0 } } } }) do
      expect do
        client.update_attachment(**binding_args, snapshot: snapshot, event_id: Digest::SHA256.hexdigest('another input'))
      end.to raise_error(ArgumentError, /frequency_saturation/)
    end
  end

  it 'requires enough matching elapsed intervals and honors the active gap multiplier' do
    now = Time.utc(2026, 12, 22)
    pattern = { success: true, sample_count: 4, intervals: [50, 100, 150], last_event_id: event_id, last_contact_at: now - 201 }
    args = binding_args.merge(snapshot: snapshot, min_intervals: 3, now: now)
    expect(client.reflect_on_bonds(**args, pattern: pattern).dig(:partner_bond, :absence_exceeds_pattern)).to be(true)

    [{ success: false }, { sample_count: 2 }, { intervals: [1, 1] }, { intervals: [0, 2, 3] },
     { intervals: [1, Float::NAN, 3] }, { last_event_id: 'unrelated' },
     { last_contact_at: now - 200 }, { last_contact_at: now + 10 }].each do |override|
      result = client.reflect_on_bonds(**args, pattern: pattern.merge(override))
      expect(result.dig(:partner_bond, :absence_exceeds_pattern)).to be(false)
    end

    Legion::Settings.with_overlay(extensions: { agentic: { social: { attachment: { absence_gap_multiplier: 3 } } } }) do
      expect(client.reflect_on_bonds(**args, pattern: pattern).dig(:partner_bond, :absence_exceeds_pattern)).to be(false)
    end
  end
end
