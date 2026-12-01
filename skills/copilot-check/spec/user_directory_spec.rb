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

  describe '.in_repository' do
    let(:runner) { SkillSupport::CommandRunner.new }
    let(:work) { sandbox.work_directory }

    def in_repository(directory, runner: self.runner)
      described_class.in_repository({ 'CLAUDE_CONFIG_DIR' => directory }, work, runner)
    end

    before { system('git', '-C', work, 'commit', '--quiet', '--allow-empty', '-m', 'First', exception: true) }

    it "is '' for a worktree's top level, through a link too, and the path in it for a directory inside one, as " \
       '~/.claude linked to ~/dotfiles/claude is' do
      linked = sandbox.path('linked').tap { |path| system('git', '-C', work, 'worktree', 'add', '--quiet', path) }
      link = sandbox.path('link-to-work').tap { |path| File.symlink(work, path) }
      claude = File.join(work, 'claude').tap { |path| FileUtils.mkdir_p(path) }
      home_claude = sandbox.path('home-claude').tap { |path| File.symlink(claude, path) }

      expect([work, linked, link, home_claude].map { |directory| in_repository(directory) })
        .to eq(['', '', '', 'claude'])
    end

    it "is nil, asking git nothing, for a user directory that doesn't exist, and nil for one in no repository " \
       'or in another' do
      plain = sandbox.path('plain').tap { |path| FileUtils.mkdir_p(path) }
      other = sandbox.path('other').tap { |path| system('git', 'init', '--quiet', path, exception: true) }

      expect(described_class.in_repository({ 'HOME' => home }, work, fake_runner)).to be_nil
      expect(fake_runner.calls).to eq([])
      expect([in_repository(plain), in_repository(other)]).to eq([nil, nil])
    end

    it 'fails as a tool when git fails on the user directory, or refuses one with a .git above it, naming no path' do
      inside = File.join(work, 'sub').tap { |path| FileUtils.mkdir_p(path) }
      argv = ['git', '-C', inside, *CopilotCheck::WorktreeIdentity::TOP_LEVEL_AND_COMMON_DIRECTORY]
      fake_runner.expect_call(argv, exit_status: 1, stderr: "fatal: #{inside}\n")
      fake_runner.expect_call(argv, exit_status: 128, stderr: "fatal: detected dubious ownership in #{inside}\n")

      2.times do
        expect { in_repository(inside, runner: fake_runner) }
          .to raise_error(described_class::Unreadable) { |error| expect(error.message).not_to include(sandbox.root) }
      end
    end
  end
end
