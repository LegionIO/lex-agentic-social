# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require_relative '../../../../../../scripts/migrate_trust_to_apollo'

RSpec.describe Legion::Extensions::Agentic::Social::Trust::Migration do
  let(:entries) { Legion::Data::Model::Local::Social::TrustEntry }
  let(:store) { double('acknowledging knowledge store') }

  around do |example|
    registered = Legion::Data::Local.registered_migrations.dup
    Dir.mktmpdir('social-legacy-trust-') do |directory|
      Legion::Settings.with_overlay(data: { log: false, local: { query_log: false } }) do
        Legion::Data::Local.setup(database: File.join(directory, 'legacy.sqlite3'))
        Legion::Data::Local.register_migrations(name: :legacy_trust,
                                                path: File.expand_path('../../../../../../lib/legion/extensions/agentic/social/trust/local_migrations',
                                                                       __dir__))
        require 'legion/extensions/agentic/social/trust/models/trust_entry'
        entries.on.insert(agent_id: 'agent-a', domain: 'code', created_at: Time.now.utc)
        example.run
      ensure
        Legion::Data::Local.shutdown
        Legion::Data::Local.reset!
        registered.each { |name, path| Legion::Data::Local.register_migrations(name: name, path: path) }
      end
    end
  end

  it 'preserves source rows unless the knowledge store explicitly acknowledges success' do
    original = entries.legacy_rows
    allow(store).to receive(:upsert).and_return({ success: false })
    expect(described_class.run(store: store)).to include(success: false, migrated: 0, removed: 0, reason: :unacknowledged_rows)
    expect(entries.legacy_rows).to eq(original)
  end

  it 'removes only acknowledged rows and keeps the serialized content contract' do
    expect(store).to receive(:upsert).with(
      content: an_instance_of(String), tags: %w[trust trust_entry agent-a code], source_channel: 'migration', confidence: 0.9
    ) do |**payload|
      expect(Legion::JSON.load(payload[:content])).to include(agent_id: 'agent-a', domain: 'code', interaction_count: 0)
      { success: true }
    end
    expect(described_class.run(store: store)).to include(success: true, migrated: 1, removed: 1)
    expect(entries.legacy_rows).to be_empty
  end

  it 'preserves changed and newly observed rows rather than deleting an entire table' do
    allow(store).to receive(:upsert) do
      entries.on.where(agent_id: 'agent-a').update(interaction_count: 1)
      entries.on.insert(agent_id: 'agent-b', domain: 'code', created_at: Time.now.utc)
      { success: true }
    end
    expect(described_class.run(store: store)).to include(success: false, migrated: 1, removed: 0, reason: :source_changed)
    expect(entries.legacy_rows.map { |row| [row[:agent_id], row[:interaction_count]] }).to eq([['agent-a', 1], ['agent-b', 0]])
  end

  it 'surfaces an ambiguous cleanup failure without claiming rollback' do
    allow(store).to receive(:upsert).and_return({ success: true })
    allow(entries).to receive(:delete_legacy_rows).and_raise(Sequel::DatabaseError, 'synthetic cleanup failure')
    expect { described_class.run(store: store) }.to raise_error(IOError, 'Legacy trust migration storage failed')
    expect(entries.legacy_rows.size).to eq(1)
  end
end
