# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/check'
require_relative '../lib/repo_consistency/in_step/hunks'
require_relative '../lib/repo_consistency/in_step/staged_changes'

RSpec.describe RepoConsistency::InStep::Check do
  let(:pair_md) { text('intro', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', 'outro') }
  let(:pair_rb) { text('A = 1', '# in-step: pair', '# one', '# two', '# /in-step: pair') }

  def text(*lines)
    lines.map { |line| "#{line}\n" }.join
  end

  def parses(files)
    files.to_h { |path, content| [path, RepoConsistency::InStep::Markers.parse(path, content)] }
  end

  def edit(path, old: [], new: [], from: path)
    [RepoConsistency::InStep::StagedChanges::Change.new(old_path: from, new_path: path),
     RepoConsistency::InStep::Hunks::Lines.new(old: old, new: new)]
  end

  def judge(index, edits, base: index)
    described_class.call(index: parses(index), base: parses(base), edits: edits)
  end

  def places(blocks)
    blocks.map { |block| [block.path, block.first_line] }
  end

  it 'passes a commit that changes every block of a label, or none' do
    index = { 'a.md' => pair_md, 'b.rb' => pair_rb }

    expect(judge(index, [edit('a.md', old: [3..3], new: [3..3]), edit('b.rb', old: [3..3], new: [3..3])])).to eq([])
    expect(judge(index, [edit('a.md', old: [1..1], new: [1..1]), edit('a.md', old: [6..6], new: [6..7])])).to eq([])
  end

  it 'fails a commit that changes one block of a label, naming the others' do
    problems = judge({ 'a.md' => pair_md, 'b.rb' => pair_rb }, [edit('a.md', old: [4..4], new: [4..4])])

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(problems.first.label).to eq('pair')
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
    expect(places(problems.first.changed)).to eq([['a.md', 2]])
  end

  it 'counts a change to a marker line as a change to its block' do
    problems = judge({ 'a.md' => pair_md, 'b.rb' => pair_rb }, [edit('b.rb', old: [5..5], new: [5..5])])

    expect(places(problems.first.unchanged)).to eq([['a.md', 2]])
  end

  it "counts a deletion inside a block, which shows on HEAD's side only, against the block in the index" do
    after = text('intro', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'outro')
    index = { 'a.md' => after, 'b.rb' => pair_rb }

    problems = judge(index, [edit('a.md', old: [4..4])], base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.changed)).to eq([['a.md', 2]])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'follows a renamed file, so a deletion in it counts against the block at its new path' do
    after = text('intro', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'outro')

    problems = judge({ 'c.md' => after, 'b.rb' => pair_rb }, [edit('c.md', from: 'a.md', old: [4..4])],
                     base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to eq([['c.md', 2]])
  end

  it 'fails a group that loses a block while the others stay as they were' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    index = { 'b.rb' => pair_rb, 'c.md' => third }

    problems = judge(index, [edit(nil, from: 'a.md', old: [1..6])], base: { 'a.md' => pair_md })

    expect(places(problems.first.unchanged)).to contain_exactly(['b.rb', 2], ['c.md', 1])
  end

  it 'fails a label that marks one block only, wherever it is in the index' do
    alone = text('<!-- in-step: alone -->', '<!-- /in-step: alone -->')
    index = { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => alone }

    problems = judge(index, [edit('a.md', old: [1..1], new: [1..1])])

    expect(problems.map(&:class)).to eq([described_class::Lone])
    expect(places([problems.first.block])).to eq([['c.md', 1]])
  end

  it "passes on each file's marker faults" do
    index = { 'a.md' => text('<!-- in-step: open -->') }

    expect(judge(index, []).map(&:kind)).to eq([:unclosed])
  end
end
