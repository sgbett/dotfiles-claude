# frozen_string_literal: true

require_relative '../lib/copilot_check/import_targets'
require_relative 'support/gate_calls'

# Against directories in the sandbox, with git's worktree listing faked.
RSpec.describe CopilotCheck::ImportTargets do
  include CopilotCheck::Testing::GateCalls

  let(:work) { sandbox.work_directory }
  let(:home) { sandbox.path('home').tap { |path| FileUtils.mkdir_p(path) } }

  # Resolutions with the repository's worktrees at +worktrees+.
  def targets(*worktrees, home: self.home)
    argv, stdout = worktree_listing(*worktrees)
    fake_runner.expect_call(argv, stdout: stdout)
    roots = CopilotCheck::LocalRoots.new(fake_runner, checkout: work)
    described_class.new(roots, home: home)
  end

  # Resolutions that never read the worktrees.
  def relative(home: self.home)
    described_class.new(CopilotCheck::LocalRoots.new(fake_runner, checkout: work), home: home)
  end

  it "resolves a relative path from the importing file's directory, its . and .. segments as written" do
    expect([relative.import('docs/CLAUDE.md', 'a.md'), relative.import('docs/x/CLAUDE.md', './../b/./c.md'),
            relative.import('CLAUDE.md', 'Docs//A.md'), relative.import('CLAUDE.md', '.')])
      .to eq([%w[docs/a.md], %w[docs/b/c.md], %w[Docs/A.md], []])
  end

  it 'reads a link the same way, but expands no ~ in its target' do
    expect([relative.link('.claude/rules/x.md', '../plans/p.md'), relative.link('a', '~/x.md')])
      .to eq([%w[.claude/plans/p.md], %w[~/x.md]])
  end

  it 'maps an absolute or home path into the repository through any worktree, ignoring case, and nothing else' do
    claude = File.join(home, '.claude').tap { |path| FileUtils.mkdir_p(path) }
    resolver = targets(work, claude)

    expect([resolver.import('CLAUDE.md', '~/.claude/profiles/x.md'), resolver.import('CLAUDE.md', "#{work}/docs/a.md"),
            resolver.import('CLAUDE.md', "#{work.upcase}/docs/../B.md"), resolver.import('CLAUDE.md', '/etc/hosts'),
            resolver.import('CLAUDE.md', work), resolver.import('CLAUDE.md', '~/notes.md')])
      .to eq([%w[profiles/x.md], %w[docs/a.md], %w[B.md], [], [], []])
  end

  it 'maps a relative path that leaves the repository back in only where it reaches a worktree again' do
    resolver = targets(work)

    expect([resolver.import('CLAUDE.md', '../work/docs/a.md'), resolver.import('CLAUDE.md', '../elsewhere/a.md')])
      .to eq([%w[docs/a.md], []])
  end

  it 'maps through symlinks on this machine, to a worktree or to a directory inside one' do
    real = sandbox.path('real-home', '.claude').tap { |path| FileUtils.mkdir_p(path) }
    linked = sandbox.path('linked-home').tap { |path| File.symlink(File.dirname(real), path) }
    inside = File.join(work, 'claude').tap { |path| FileUtils.mkdir_p(path) }
    user = sandbox.path('user').tap { |path| File.symlink(inside, path) }

    expect(targets(real, home: linked).import('CLAUDE.md', '~/.claude/plans/new.md')).to eq(%w[plans/new.md])
    expect(targets(work).import('CLAUDE.md', "#{user}/x.md")).to eq(%w[claude/x.md])
  end

  it 'tells whether it can resolve an import from the home directory' do
    expect([relative.home?, relative(home: nil).home?]).to eq([true, false])
  end

  it 'maps no home path when the environment gives no home directory' do
    expect(relative(home: nil).import('CLAUDE.md', '~/.claude/x.md')).to eq([])
  end

  it 'fails as a tool when git cannot list the worktrees, naming no path' do
    fake_runner.expect_call(worktree_listing(work).first, exit_status: 128, stderr: "fatal: #{work}\n")
    resolver = described_class.new(CopilotCheck::LocalRoots.new(fake_runner, checkout: work), home: home)

    expect { resolver.import('CLAUDE.md', '/x.md') }
      .to raise_error(CopilotCheck::LocalRoots::Unreadable) { |error| expect(error.message).not_to include(sandbox.root) }
  end
end
