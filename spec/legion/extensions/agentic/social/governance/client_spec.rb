# frozen_string_literal: true

require 'legion/extensions/agentic/social/governance/client'

RSpec.describe Legion::Extensions::Agentic::Social::Governance::Client do
  it 'keeps human deliberation closed without reading proposal storage' do
    expect(Legion::Extensions::Agentic::Social::Governance::Helpers::Proposal).not_to receive(:new)
    result = described_class.new.validate_action(layer: :human_deliberation, action: 'extinction_escalate_4')
    expect(result).to eq(allowed: false, layer: :human_deliberation, reason: :requires_human_approval)
  end

  it 'responds to governance runner methods' do
    client = described_class.new
    expect(client).to respond_to(:create_proposal)
    expect(client).to respond_to(:vote_on_proposal)
    expect(client).to respond_to(:get_proposal)
    expect(client).to respond_to(:open_proposals)
    expect(client).to respond_to(:validate_action)
  end
end
