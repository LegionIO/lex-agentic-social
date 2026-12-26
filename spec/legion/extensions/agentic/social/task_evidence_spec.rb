# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/social/task_evidence'

RSpec.describe Legion::Extensions::Agentic::Social::TaskEvidence do
  let(:scope) { { identity: 'person', agent_id: 'installation', context_key: 'global', generation: 'a' * 64, event_id: 'b' * 64 } }
  let(:client) { Legion::Extensions::Agentic::Social::Social::Client.new }
  let(:subject_data) do
    Legion::Extensions::Agentic::Social::Attachment::Subject.new(**scope.slice(:identity, :agent_id), scope: 'c' * 64)
  end
  let(:snapshot) do
    subject_data.accept(snapshot: nil, event_id: scope[:event_id], channel_id: :api, direct_address: true)[:snapshot]
  end
  let(:choice) { { id: "#{'d' * 64}.0", task: 'release_review', source: 'human', action: 'rollback', outcome: 'accepted' } }
  let(:check) { { id: 'e' * 64, task: 'release_review', source: 'verified', method: 'contract_diff', focus: 'rollback', success: false, at: 1 } }

  def evidence(choices:, outcomes:, **)
    described_class.new(subject: subject_data, snapshot: snapshot, task: 'release_review', choices: choices, outcomes: outcomes,
                        context_key: scope[:context_key], generation: scope[:generation])
  end

  it 'separates human decisions, verified technical outcomes and unseen reliability across repeats' do
    decisions = [choice, choice, choice.merge(task: 'debugging'), choice.merge(id: '1' * 64, source: 'assistant')]
    trials = [check, check, check.merge(task: 'debugging'), check.merge(id: '2' * 64, source: 'assistant', success: true)]
    accepted = evidence(choices: decisions, outcomes: trials)
    2.times do
      result = client.update_social(task_evidence: accepted, **scope)
      expect(result[:task_evidence]).to include(contact_count: 1, accepted: 1, rejected: 0, choice_count: 1, check_count: 1, passed: 0)
      expect(result).to include(reputation_updates: [], ledger_size: 0)
      expect(result.to_s).not_to include(scope[:identity], scope[:event_id], check[:id])
    end
    rejected = evidence(choices: [choice.merge(outcome: 'rejected')], outcomes: [check.merge(success: true)])
    expect(client.update_social(task_evidence: rejected, **scope)[:task_evidence]).to include(accepted: 0, rejected: 1, passed: 1)
  end

  it 'drops conflicted receipts, malformed choices and unverified client values' do
    values = [choice, choice.merge(outcome: 'rejected'), choice.merge(id: '3' * 64, outcome: 'delivered'),
              choice.merge(id: '4' * 64, identity: 'another')]
    expect(described_class.choices(task: 'release_review', records: values)).to be_empty
    expect(client.update_social(task_evidence: { choices: [choice] }, **scope)).not_to have_key(:task_evidence)
  end

  it 'does not project another event, owner, generation, project or agent' do
    accepted = evidence(choices: [choice], outcomes: [])
    scope.each_key do |field|
      args = scope.merge(field => '5' * 64)
      expect(client.update_social(task_evidence: accepted, **args)).not_to have_key(:task_evidence)
    end
  end

  it 'preserves ordered pairwise preferences and direct rejections for the single task' do
    paired = { id: 'f' * 64, task: 'release_review', source: 'human', winner: 'rollback', loser: 'upgrade' }
    rejection = choice.merge(outcome: 'rejected')
    observations = [paired, choice.merge(task: 'code_review'), paired, rejection]
    expect(described_class.choices(task: 'release_review', records: observations)).to eq([paired, rejection])
  end
end
