# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/report'

RSpec.describe RepoConsistency::InStep::Report do
  def block(path, first, last, label: 'pair')
    RepoConsistency::InStep::Block.new(label: label, path: path, first_line: first, last_line: last)
  end

  it 'leads with the fix, then names the label and each block by path and lines, the unchanged first' do
    problem = RepoConsistency::InStep::Check::OutOfStep.new(label: 'pair', changed: [block('a.md', 2, 9)],
                                                            unchanged: [block('b.rb', 4, 7)])

    expect(described_class.render([problem])).to eq(
      "in-step: bring the others into step and stage them in this commit; blocks marked \"pair\":\n  " \
      "not changed: b.rb lines 4-7\n  changed:     a.md lines 2-9\n"
    )
  end

  it 'gives a lone block and each kind of marker fault its fix' do
    problems = [RepoConsistency::InStep::Check::Lone.new(block: block('c.md', 1, 3, label: 'alone')),
                RepoConsistency::InStep::Fault.new(kind: :nested, path: 'd.md', line: 5, label: 'b', open_label: 'a')]

    expect(described_class.render(problems)).to eq(
      "in-step: mark the block this one restates, or remove its markers; \"alone\" marks one block only:\n  " \
      "c.md lines 1-3\n" \
      'in-step: close the open block before opening another, as blocks do not nest; nested marker "b", ' \
      "inside \"a\":\n  d.md line 5\n"
    )
  end

  it 'replaces control and formatting characters in a path, and offers no way round the check' do
    problem = RepoConsistency::InStep::Check::Lone.new(block: block("e\e[2J\u202Ef.md\n", 1, 2))

    output = described_class.render([problem])

    expect(output).to include("  e?[2J?f.md? lines 1-2\n")
    expect(output).not_to match(/no-verify|bypass|skip/i)
  end

  it 'reports a fault in the hook as one, on one line, cleaned' do
    error = SkillSupport::CommandNotFound.new("git\e]0;x\a")

    expect(described_class.fault(error)).to eq(
      'in-step: fault in the hook itself, not drift; the commit stops until it is fixed: ' \
      "git?]0;x? is not installed or not on PATH\n"
    )
    expect(described_class.fault(SkillSupport::Error.new("one\n  two\n"))).to end_with(": one two\n")
  end
end
