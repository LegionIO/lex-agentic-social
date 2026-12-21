# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require 'legion/extensions/agentic/social/settings'

RSpec.describe Legion::Extensions::Agentic::Social do
  it 'registers defaults on a standalone calibration require and replays them across a real settings reload' do
    Dir.mktmpdir do |dir|
      script = <<~RUBY
        require 'legion/settings'

        file = File.join(Dir.home, 'profile.json')
        overrides = { calibration: { learning_rate: 0 }, initiative: { cooldown_days: { asked: 10 } },
                      mirror: { default_resonance: 0, simulation_confidence: 0.75 } }
        File.write(file, Legion::JSON.dump({ extensions: { agentic: { social: overrides, neighbor: { active: true } } } }))
        Legion::Settings.load(config_file: file, force: true)
        require 'legion/extensions/agentic/social/calibration'
        require 'legion/extensions/agentic/social/mirror/client'

        client = Legion::Extensions::Agentic::Social::Mirror::Client.new
        event = client.observe_action(agent_id: 'first', action_type: :movement)[:event]
        abort 'wrong initial resonance' unless client.empathic_resonance(agent_id: 'first')[:resonance] == 0
        abort 'wrong confidence' unless client.simulate_action(event_id: event[:id])[:simulation][:confidence] == 0.75

        first = Legion::Extensions::Agentic::Social.settings
        abort 'lost sibling' unless Legion::Settings[:extensions][:agentic][:neighbor][:active]
        abort 'wrong nested defaults' unless first[:initiative][:cooldown_days].values_at(:asked, :corrected) == [10, 30]
        abort 'lost zero' unless first[:calibration][:learning_rate].zero?
        abort 'no standalone classifier' unless Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'Perfect') == :positive

        overrides = { initiative: { confirm_conflicts: false }, calibration: { ignored_phrases: ['Perfect'] } }
        File.write(file, Legion::JSON.dump({ extensions: { agentic: { social: overrides } } }))
        Legion::Settings.reload!
        second = Legion::Extensions::Agentic::Social.settings
        abort 'stale resonance' unless client.empathic_resonance(agent_id: 'new')[:resonance] == 0.5
        abort 'lost existing record' unless client.empathic_resonance(agent_id: 'first')[:resonance] == 0.1
        abort 'stale simulation confidence' unless client.simulate_action(event_id: event[:id])[:simulation][:confidence] == 0.5
        abort 'lost false' unless second[:initiative][:confirm_conflicts] == false
        abort 'stale cooldown' unless second[:initiative][:cooldown_days][:asked] == 7
        abort 'stale classifier' unless Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'Perfect') == :neutral
      RUBY
      _output, error, status = Open3.capture3({ 'HOME' => dir, 'LEGION_DNS_BOOTSTRAP' => 'false' }, RbConfig.ruby, '-e', script, chdir: dir)
      expect(status.success?).to be(true), error
    end
  end

  it 'isolates profiles on simultaneous nested client calls, including an explicit zero' do
    threads = [0.0, 0.2].map do |reward|
      Thread.new do
        Legion::Settings.with_overlay(extensions: { agentic: { social: { trust: { reinforcement: reward } } } }) do
          client = Legion::Extensions::Agentic::Social::Trust::Client.new
          client.record_trust_interaction(agent_id: 'peer', positive: true)[:composite]
        end
      end
    end
    expect(threads.map(&:value)).to eq([0.3, 0.5])
    expect(described_class.settings[:trust][:reinforcement]).to eq(0.05)
  end
end
