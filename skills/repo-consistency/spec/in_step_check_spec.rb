# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/check'
require_relative '../lib/repo_consistency/in_step/hunks'
require_relative '../lib/repo_consistency/in_step/staged_changes'

RSpec.describe RepoConsistency::InStep::Check do
  let(:pair_md) { text('intro', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', 'outro') }
  let(:pair_rb) { text('A = 1', '# in-step: pair', '# one', '# two', '# /in-step: pair') }
  let(:pair_md_edited) { pair_md.sub('two', 'TWO') }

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
    problems = judge({ 'a.md' => pair_md_edited, 'b.rb' => pair_rb }, [edit('a.md', old: [4..4], new: [4..4])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(problems.first.label).to eq('pair')
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
    expect(places(problems.first.changed)).to eq([['a.md', 2]])
  end

  it 'counts a change to a marker line as a change to its block' do
    rewritten = pair_rb.sub('# /in-step: pair', '#  /in-step: pair')
    problems = judge({ 'a.md' => pair_md, 'b.rb' => rewritten }, [edit('b.rb', old: [5..5], new: [5..5])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.unchanged)).to eq([['a.md', 2]])
  end

  it "counts a deletion inside a block, which shows on HEAD's side only, against the block in the index" do
    after = text('intro', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'outro')
    index = { 'a.md' => after, 'b.rb' => pair_rb }

    problems = judge(index, [edit('a.md', old: [4..4])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.changed)).to eq([['a.md', 2]])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'follows a renamed file, so a deletion in it counts against the block at its new path' do
    after = text('intro', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'outro')

    problems = judge({ 'c.md' => after, 'b.rb' => pair_rb },
                     [edit('c.md', from: 'a.md', old: [4..4])], base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to eq([['c.md', 2]])
  end

  it 'passes a block added whole to a group whose other blocks stay as they were' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    index = { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => third }

    expect(judge(index, [edit('c.md', from: nil, new: [1..3])], base: {})).to eq([])
    expect(judge(index.merge('a.md' => "#{pair_md}#{third}"), [edit('a.md', new: [7..9])], base: index)).to eq([])
  end

  it 'passes a group that loses a block whole while the others stay as they were' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    index = { 'b.rb' => pair_rb, 'c.md' => third }

    expect(judge(index, [edit(nil, from: 'a.md', old: [1..6])], base: { 'a.md' => pair_md }))
      .to eq([])
    expect(judge(index.merge('a.md' => text('intro', 'outro')), [edit('a.md', old: [2..5])],
                 base: { 'a.md' => pair_md })).to eq([])
  end

  it 'fails a group left with one block when another is removed whole' do
    problems = judge({ 'b.rb' => pair_rb }, [edit(nil, from: 'a.md', old: [1..6])], base: { 'a.md' => pair_md })

    expect(problems.map(&:class)).to eq([described_class::Lone])
    expect(places([problems.first.block])).to eq([['b.rb', 2]])
  end

  it 'still fails a change inside a block when the commit also adds a block to its group' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    index = { 'a.md' => pair_md_edited, 'b.rb' => pair_rb, 'c.md' => third }

    problems = judge(index, [edit('a.md', old: [4..4], new: [4..4]), edit('c.md', from: nil, new: [1..3])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.changed)).to contain_exactly(['a.md', 2], ['c.md', 1])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'fails a group that loses one block whole and gains another, as a block moved and rewritten would' do
    moved = text('<!-- in-step: pair -->', 'rewritten', '<!-- /in-step: pair -->')
    index = { 'b.rb' => pair_rb, 'c.md' => moved }

    problems = judge(index, [edit(nil, from: 'a.md', old: [1..6]), edit('c.md', from: nil, new: [1..3])],
                     base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to eq([['c.md', 1]])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'counts a deletion against the block its gap lands in, wherever a new one lands in the file' do
    new_first = text('<!-- in-step: pair -->', 'new', '<!-- /in-step: pair -->')
    after = text('intro', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'outro')
    index = { 'a.md' => "#{new_first}#{after}", 'b.rb' => pair_rb }

    problems = judge(index, [edit('a.md', old: [4..4], new: [1..3])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.changed)).to contain_exactly(['a.md', 1], ['a.md', 5])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'counts a deletion against the block it was in, not the next, when an earlier block of its label leaves' do
    block = ->(*lines) { ['<!-- in-step: x -->', *lines, '<!-- /in-step: x -->'] }
    before = { 'a.md' => text(*block.call('z'), *block.call('a1', 'gone'), *block.call('a2', 'more')),
               'b.md' => text(*block.call('b', 'gone')) }
    index = { 'a.md' => text('z', *block.call('a1'), *block.call('a2', 'more')), 'b.md' => text(*block.call('b')) }

    problems = judge(index, [edit('a.md', old: [1..1, 3..3, 6..6]),
                             edit('b.md', old: [3..3])], base: before)

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(places(problems.first.unchanged)).to eq([['a.md', 5]])
    expect(places(problems.first.changed)).to contain_exactly(['a.md', 2], ['b.md', 1])
  end

  it 'credits no block with a deletion whose gap falls outside every block' do
    before = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', 'gone')
    index = { 'a.md' => text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->'), 'b.rb' => pair_rb }

    expect(judge(index, [edit('a.md', old: [4..4])],
                 base: { 'a.md' => before, 'b.rb' => pair_rb })).to eq([])
  end

  it 'names a block whose markers the commit removed, its text kept, as having left the group' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    index = { 'a.md' => text('intro', 'one', 'two', 'outro'), 'b.rb' => pair_rb, 'c.md' => third }

    problems = judge(index, [edit('a.md', old: [2..2, 5..5])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => third })

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(places(problems.first.left)).to eq([['a.md', 2]])
    expect(places(problems.first.unchanged)).to contain_exactly(['b.rb', 2], ['c.md', 1])
    expect(problems.first.changed).to eq([])
  end

  it 'names no block as having left when a rewritten marker keeps its label' do
    rewritten = pair_md.sub('<!-- in-step: pair -->', '<!--  in-step: pair -->')
    problems = judge({ 'a.md' => rewritten, 'b.rb' => pair_rb }, [edit('a.md', old: [2..2], new: [2..2])],
                     base: { 'a.md' => pair_md, 'b.rb' => pair_rb })

    expect(places(problems.first.changed)).to eq([['a.md', 2]])
    expect(problems.first.left).to eq([])
  end

  it 'names a block that drops out of the parse with none of its lines removed as having left the group' do
    third = text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->')
    fenced = text('```', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', '```')
    base = { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => third }

    problems = judge(base.merge('c.md' => fenced), [edit('c.md', new: [1..1, 5..5])], base: base)

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(places(problems.first.left)).to eq([['c.md', 1]])
    expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 2], ['b.rb', 2])
  end

  it 'passes a block whose text is new to its file while every block of its label there keeps its own' do
    joined = text('<!-- in-step: pair -->', 'new', '<!-- /in-step: pair -->', *pair_md.lines(chomp: true).drop(1))
    base = { 'a.md' => pair_md.lines.drop(1).join, 'b.rb' => pair_rb }

    expect(judge(base.merge('a.md' => joined), [edit('a.md', new: [2..4])], base: base)).to eq([])
  end

  it 'passes a block removed whole directly above another of its label, though git keeps the marker they share' do
    joined = text('<!-- in-step: pair -->', 'new', '<!-- /in-step: pair -->', *pair_md.lines(chomp: true).drop(1))
    index = { 'a.md' => pair_md.lines.drop(1).join, 'b.rb' => pair_rb }

    expect(judge(index, [edit('a.md', old: [2..4])], base: index.merge('a.md' => joined))).to eq([])
  end

  context 'with two blocks of a label back to back' do
    let(:block) { ->(*lines) { ['<!-- in-step: x -->', *lines, '<!-- /in-step: x -->'] } }
    let(:base) { { 'a.md' => text(*block.call('new'), *block.call('old')), 'b.md' => text(*block.call('old')) } }

    it 'passes the first removed whole, though git deletes its content and closing marker and the next opening one' do
      index = base.merge('a.md' => text(*block.call('old')))

      expect(judge(index, [edit('a.md', old: [2..4])], base: base)).to eq([])
    end

    it 'names the first as having left when its markers go but its content stays, unmarked' do
      index = base.merge('a.md' => text('new', *block.call('old')))

      problems = judge(index, [edit('a.md', old: [1..1, 3..3])], base: base)

      expect(problems.map(&:class)).to eq([described_class::OutOfStep])
      expect(places(problems.first.left)).to eq([['a.md', 1]])
      expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 2], ['b.md', 1])
    end

    it "passes the first removed whole above an empty one, though git deletes the empty one's opening marker" do
      before = { 'a.md' => text(*block.call('gone'), *block.call), 'b.md' => text(*block.call) }

      expect(judge(before.merge('a.md' => text(*block.call)), [edit('a.md', old: [2..4])], base: before)).to eq([])
    end

    it 'counts a block emptied of its content as changed, its markers kept' do
      index = base.merge('a.md' => text(*block.call, *block.call('old')))

      problems = judge(index, [edit('a.md', old: [2..2])], base: base)

      expect(places(problems.first.changed)).to eq([['a.md', 1]])
      expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 3], ['b.md', 1])
    end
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
