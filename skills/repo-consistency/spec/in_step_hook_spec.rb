# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step'

RSpec.describe RepoConsistency::InStep::Hook do
  let(:head) { 'a' * 40 }
  let(:err) { StringIO.new }

  def git(*arguments)
    ['git', '--no-optional-locks', *arguments]
  end

  def expect_head
    fake_runner.expect_call(git('rev-parse', '--verify', '--quiet', 'HEAD^{commit}'), stdout: "#{head}\n")
  end

  def expect_changes(stdout)
    fake_runner.expect_call(git('diff', '--cached', '--name-status', '-z', '-M', '--no-relative', '--no-ext-diff',
                                head, '--'), stdout: stdout)
  end

  def grep(cached: false, tree: nil, paths: [])
    git('--literal-pathspecs', 'grep', *('--cached' if cached), '-l', '-z', '--full-name', '--no-color', '-i', '-E',
        '-e', RepoConsistency::InStep::Markers::TOKEN, *tree, '--', *paths)
  end

  def run_hook(runner = fake_runner)
    described_class.call(runner: runner, err: err)
  end

  it 'reads nothing more when no Markdown or Ruby file changes' do
    expect_head
    expect_changes("M\0notes.txt\0A\0image.png\0")

    expect([run_hook, err.string]).to eq([0, ''])
  end

  it 'reads no file when no changed Markdown or Ruby file holds a marker, in the index or in HEAD' do
    expect_head
    expect_changes("M\0README.md\0D\0old.rb\0")
    fake_runner.expect_call(grep(cached: true), stdout: "other.md\0", exit_status: 0)
    fake_runner.expect_call(grep(tree: head, paths: %w[README.md old.rb]), exit_status: 1)

    expect([run_hook, err.string]).to eq([0, ''])
  end

  it 'reports output it cannot read as a fault in the hook, not drift, and fails closed' do
    expect_head
    expect_changes("X\0README.md\0")

    expect(run_hook).to eq(1)
    expect(err.string).to start_with('in-step: fault in the hook itself, not drift;')
    expect(err.string).to include('a status this hook does not read')
  end

  it 'reports git failing, or missing, as a fault in the hook' do
    fake_runner.expect_call(git('rev-parse', '--verify', '--quiet', 'HEAD^{commit}'), exit_status: 128,
                                                                                      stderr: "fatal: bad\n")
    missing = Object.new
    def missing.run(*)
      raise SkillSupport::CommandNotFound, 'git'
    end

    expect(run_hook).to eq(1)
    expect(run_hook(missing)).to eq(1)
    expect(err.string.lines).to all(start_with('in-step: fault in the hook itself, not drift;'))
    expect(err.string).to include('exited 128: fatal: bad').and include('git is not installed or not on PATH')
  end
end
