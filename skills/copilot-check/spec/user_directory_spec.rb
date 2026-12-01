# frozen_string_literal: true

require_relative '../lib/copilot_check/user_directory'

RSpec.describe CopilotCheck::UserDirectory do
  let(:home) { sandbox.path('home') }

  describe '.path' do
    it 'is CLAUDE_CONFIG_DIR when set, else .claude in the home directory, else nothing' do
      expect([described_class.path('CLAUDE_CONFIG_DIR' => '/config', 'HOME' => home),
              described_class.path('CLAUDE_CONFIG_DIR' => '', 'HOME' => home),
              described_class.path('HOME' => home), described_class.path('HOME' => ''), described_class.path({})])
        .to eq(['/config', File.join(home, '.claude'), File.join(home, '.claude'), nil, nil])
    end
  end

  describe '.checkout_of?' do
    it 'is false, asking git nothing, of a user directory that does not exist' do
      expect(described_class.checkout_of?({ 'HOME' => home }, sandbox.work_directory, fake_runner)).to be(false)
      expect(fake_runner.calls).to eq([])
    end

    it 'fails as a tool when git fails on the user directory, naming neither it nor the checkout' do
      directory = sandbox.path('user-directory').tap { |path| FileUtils.mkdir_p(path) }
      fake_runner.expect_call(['git', '-C', directory, *CopilotCheck::WorktreeIdentity::TOP_LEVEL_AND_COMMON_DIRECTORY],
                              exit_status: 1, stderr: "fatal: #{directory}\n")

      expect { described_class.checkout_of?({ 'CLAUDE_CONFIG_DIR' => directory }, sandbox.work_directory, fake_runner) }
        .to raise_error(described_class::Unreadable) { |error| expect(error.message).not_to include(sandbox.root) }
    end
  end
end
