# frozen_string_literal: true

require 'legion/extensions/agentic/social/conflict/client'

RSpec.describe Legion::Extensions::Agentic::Social::Conflict::Runners::Conflict do
  let(:client) { Legion::Extensions::Agentic::Social::Conflict::Client.new }

  describe '#register_conflict' do
    it 'creates a conflict with recommended posture' do
      result = client.register_conflict(parties: %w[agent human], severity: :high, description: 'disagreement')
      expect(result[:conflict_id]).to match(/\A[0-9a-f-]{36}\z/)
      expect(result[:posture]).to eq(:persistent_engagement)
    end

    it 'recommends stubborn_presence for critical' do
      result = client.register_conflict(parties: %w[agent human], severity: :critical, description: 'safety issue')
      expect(result[:posture]).to eq(:stubborn_presence)
    end

    it 'rejects invalid severity' do
      result = client.register_conflict(parties: [], severity: :invalid, description: 'test')
      expect(result[:error]).to eq(:invalid_severity)
    end

    it 'preserves registration results through repeated overflow' do
      stub_const('Legion::Extensions::Agentic::Social::Conflict::Helpers::ConflictLog::MAX_CONFLICTS', 2)
      4.times do
        result = client.register_conflict(parties: %w[agent human], severity: :high, description: 'disagreement')
        expect(result).to include(conflict_id: a_kind_of(String), severity: :high, posture: :persistent_engagement)
      end
      expect(client.active_conflicts[:count]).to eq(2)
    end
  end

  describe '#add_exchange' do
    it 'records an exchange' do
      c = client.register_conflict(parties: %w[a b], severity: :medium, description: 'test')
      result = client.add_exchange(conflict_id: c[:conflict_id], speaker: 'a', message: 'I disagree')
      expect(result[:recorded]).to be true
    end
  end

  describe '#resolve_conflict' do
    it 'resolves a conflict' do
      c = client.register_conflict(parties: %w[a b], severity: :low, description: 'test')
      result = client.resolve_conflict(conflict_id: c[:conflict_id], outcome: :compromise)
      expect(result[:resolved]).to be true
    end
  end

  describe '#active_conflicts' do
    it 'lists active conflicts' do
      client.register_conflict(parties: %w[a b], severity: :low, description: 'test')
      result = client.active_conflicts
      expect(result[:count]).to eq(1)
    end
  end

  describe '#recommended_posture' do
    it 'returns posture for severity' do
      result = client.recommended_posture(severity: :critical)
      expect(result[:posture]).to eq(:stubborn_presence)
    end
  end

  describe '#check_stale_conflicts' do
    it 'returns zero stale when no conflicts exist' do
      result = client.check_stale_conflicts
      expect(result[:checked]).to eq(0)
      expect(result[:stale_count]).to eq(0)
      expect(result[:stale_ids]).to eq([])
    end

    it 'returns zero stale for recently created conflicts' do
      client.register_conflict(parties: %w[a b], severity: :low, description: 'fresh')
      result = client.check_stale_conflicts
      expect(result[:stale_count]).to eq(0)
    end

    it 'applies a changed timeout to the existing conflict and reports that interval in the offline note' do
      allow(Legion::LLM).to receive(:started?).and_return(false)
      record = client.register_conflict(parties: %w[a b], severity: :medium, description: 'fixture')
      conflict = client.get_conflict(conflict_id: record[:conflict_id])[:conflict]
      conflict[:created_at] = Time.now.utc - 90
      expect(client.check_stale_conflicts[:stale_count]).to eq(0)

      Legion::Settings.with_overlay(extensions: { agentic: { social: { conflict: { stale_timeout_seconds: 75 } } } }) do
        expect(client.check_stale_conflicts[:stale_ids]).to eq([record[:conflict_id]])
        expect(conflict[:exchanges].last[:message]).to eq('conflict marked stale — no resolution after 75 seconds')
      end
      expect(client.check_stale_conflicts[:stale_count]).to eq(0)
    end

    it 'detects stale conflicts older than the default timeout' do
      c = client.register_conflict(parties: %w[a b], severity: :medium, description: 'old')
      # Backdate the created_at timestamp
      conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
      conflict[:created_at] = Time.now.utc - (Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds] + 1)
      result = client.check_stale_conflicts
      expect(result[:stale_count]).to eq(1)
      expect(result[:stale_ids]).to include(c[:conflict_id])
    end

    it 'detects stale conflicts restored with string created_at values' do
      c = client.register_conflict(parties: %w[a b], severity: :medium, description: 'old')
      conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
      conflict[:created_at] = (Time.now.utc - (Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds] + 1)).iso8601

      result = client.check_stale_conflicts

      expect(result[:stale_count]).to eq(1)
      expect(result[:stale_ids]).to include(c[:conflict_id])
    end

    it 'does not include resolved conflicts in stale check' do
      c = client.register_conflict(parties: %w[a b], severity: :low, description: 'resolved')
      conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
      conflict[:created_at] = Time.now.utc - (Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds] + 1)
      client.resolve_conflict(conflict_id: c[:conflict_id], outcome: :closed)
      result = client.check_stale_conflicts
      expect(result[:stale_count]).to eq(0)
    end

    context 'with LLM available' do
      let(:fake_analysis_response) do
        Legion::LLM::Inference::Response.build(
          request_id: 'request', conversation_id: 'thread', stop: { reason: :end_turn },
          message: { role: :assistant, content: "RECOMMENDATION: escalate\nANALYSIS: The conflict has stalled and needs governance intervention." }
        )
      end

      before do
        allow(Legion::LLM).to receive(:started?).and_return(true)
        allow(Legion::LLM).to receive(:chat).and_return(fake_analysis_response)
      end

      it 'keeps the local stale notice when a provider filters the analysis' do
        expect(Legion::LLM).to receive(:chat).once.and_return(fake_analysis_response.with(stop: { reason: :content_filter }))
        record = client.register_conflict(parties: %w[a b], severity: :high, description: 'ongoing issue')
        conflict = client.get_conflict(conflict_id: record[:conflict_id])[:conflict]
        timeout = Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds]
        conflict[:created_at] = Time.now.utc - timeout - 1

        client.check_stale_conflicts

        expect(conflict[:exchanges].last[:message]).to eq("conflict marked stale — no resolution after #{timeout} seconds")
      end

      it 'includes LLM analysis in the stale system exchange message' do
        c = client.register_conflict(parties: %w[a b], severity: :high, description: 'ongoing issue')
        conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
        conflict[:created_at] = Time.now.utc - (Legion::Extensions::Agentic::Social.settings[:conflict][:stale_timeout_seconds] + 1)

        client.check_stale_conflicts

        exchanges = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]][:exchanges]
        expect(exchanges).not_to be_empty
        system_msg = exchanges.find { |e| e[:speaker] == :system }
        expect(system_msg).not_to be_nil
        expect(system_msg[:message]).to include('governance intervention')
      end
    end
  end

  describe '#resolve_conflict with LLM' do
    let(:fake_resolution_response) do
      content = <<~TEXT
        OUTCOME: resolved
        NOTES: Both parties reached a compromise after reviewing the evidence. Next steps include documenting the outcome and monitoring for recurrence.
      TEXT
      Legion::LLM::Inference::Response.build(
        request_id: 'request', conversation_id: 'thread', stop: { reason: :end_turn }, message: { role: :assistant, content: content }
      )
    end

    before do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      allow(Legion::LLM).to receive(:chat).and_return(fake_resolution_response)
    end

    it 'uses LLM-generated notes when no resolution_notes provided' do
      c = client.register_conflict(parties: %w[a b], severity: :medium, description: 'test conflict')
      client.resolve_conflict(conflict_id: c[:conflict_id], outcome: :compromise)

      conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
      expect(conflict[:resolution_notes]).to include('compromise')
      expect(conflict[:outcome]).to eq(:compromise)
      expect(Legion::LLM).to have_received(:chat).once
    end

    it 'preserves the requested outcome without storing notes from a failed response' do
      expect(Legion::LLM).to receive(:chat).once.and_return(fake_resolution_response.with(stop: { reason: :error }))
      record = client.register_conflict(parties: %w[a b], severity: :medium, description: 'test conflict')
      client.resolve_conflict(conflict_id: record[:conflict_id], outcome: :compromise)

      expect(client.get_conflict(conflict_id: record[:conflict_id])[:conflict]).to include(outcome: :compromise, resolution_notes: nil)
    end

    it 'leaves the conflict open if an inference contract is broken' do
      conflict = client.register_conflict(parties: %w[a b], severity: :medium, description: 'test conflict')
      expect(Legion::LLM).to receive(:chat).once.and_raise(NoMethodError, 'broken contract')
      expect { client.resolve_conflict(conflict_id: conflict[:conflict_id], outcome: :compromise) }.to raise_error(NoMethodError, 'broken contract')
      expect(client.get_conflict(conflict_id: conflict[:conflict_id])[:conflict]).to include(status: :active, outcome: nil)
    end

    it 'preserves caller-provided resolution_notes over LLM' do
      expect(Legion::Extensions::Agentic::Social::Conflict::Helpers::LlmEnhancer.log).not_to receive(:unknown)
      expect(Legion::LLM).not_to receive(:chat)
      c = client.register_conflict(parties: %w[a b], severity: :medium, description: 'test conflict')
      client.resolve_conflict(conflict_id: c[:conflict_id], outcome: :compromise, resolution_notes: 'manual notes')

      conflict = client.instance_variable_get(:@conflict_log).conflicts[c[:conflict_id]]
      expect(conflict[:resolution_notes]).to eq('manual notes')
    end
  end
end
