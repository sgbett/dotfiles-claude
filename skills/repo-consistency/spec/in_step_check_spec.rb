# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/check'
require_relative '../lib/repo_consistency/in_step/staged_changes'

RSpec.describe RepoConsistency::InStep::Check do
  let(:pair_md) { text('intro', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', 'outro') }
  let(:pair_rb) { text('A = 1', '# in-step: pair', '# one', '# two', '# /in-step: pair') }
  let(:pair_md_edited) { pair_md.sub('two', 'TWO') }
  let(:third) { text('<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->') }

  def text(*lines)
    lines.map { |line| "#{line}\n" }.join
  end

  def parses(files)
    files.compact.to_h { |path, content| [path, RepoConsistency::InStep::Markers.parse(path, content)] }
  end

  def change(path, from: path)
    RepoConsistency::InStep::StagedChanges::Change.new(old_path: from, new_path: path)
  end

  # +index+ and +base+ map paths to text; +changes+ name the changed files,
  # and +base+ holds HEAD's side of those that held a marker, as the hook
  # reads them. Only files with a marked extension are parsed.
  def judge(index, changes, base: {})
    marked = index.select { |path, _text| RepoConsistency::InStep::Markers.marked?(path) }
    kept = base.keys.to_h do |path|
      [path, index.fetch(changes.find { |each| each.old_path == path }&.new_path, '')]
    end
    described_class.call(index: parses(marked), base: parses(base), changes: changes, kept: kept)
  end

  def places(blocks)
    blocks.map { |block| [block.path, block.first_line] }
  end

  it 'passes a commit that changes every block of a label, or none' do
    before = { 'a.md' => pair_md, 'b.rb' => pair_rb }
    edited = { 'a.md' => pair_md_edited, 'b.rb' => pair_rb.sub('# two', '# TWO') }

    expect(judge(edited, [change('a.md'), change('b.rb')], base: before)).to eq([])
    expect(judge(before.merge('a.md' => "#{pair_md}more\n"), [change('a.md')], base: before)).to eq([])
  end

  it 'fails a commit that changes one block of a label, naming the others' do
    problems = judge({ 'a.md' => pair_md_edited, 'b.rb' => pair_rb }, [change('a.md')], base: { 'a.md' => pair_md })

    expect(problems.map(&:class)).to eq([described_class::OutOfStep])
    expect(problems.first.label).to eq('pair')
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
    expect(places(problems.first.changed)).to eq([['a.md', 2]])
    expect(problems.first.left).to eq([])
  end

  it 'counts a change to a marker line as a change to its block' do
    rewritten = pair_rb.sub('# /in-step: pair', '#  /in-step: pair')
    problems = judge({ 'a.md' => pair_md, 'b.rb' => rewritten }, [change('b.rb')], base: { 'b.rb' => pair_rb })

    expect(places(problems.first.unchanged)).to eq([['a.md', 2]])
  end

  it 'follows a renamed file, so a change in it counts against the block at its new path' do
    problems = judge({ 'c.md' => pair_md_edited, 'b.rb' => pair_rb }, [change('c.md', from: 'a.md')],
                     base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to eq([['c.md', 2]])
  end

  it 'passes a block moved to another file with its text unchanged' do
    moved = { 'b.rb' => pair_rb, 'c.md' => text('<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->') }

    expect(judge(moved, [change(nil, from: 'a.md'), change('c.md', from: nil)], base: { 'a.md' => pair_md }))
      .to eq([])
  end

  it 'passes a block added whole to a group whose other blocks stay as they were' do
    index = { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => third }

    expect(judge(index, [change('c.md', from: nil)])).to eq([])
    expect(judge(index.merge('a.md' => "#{third}#{pair_md}"), [change('a.md')], base: { 'a.md' => pair_md }))
      .to eq([])
  end

  it 'passes a group that loses a block whole while the others stay as they were' do
    index = { 'b.rb' => pair_rb, 'c.md' => third }

    expect(judge(index, [change(nil, from: 'a.md')], base: { 'a.md' => pair_md })).to eq([])
    expect(judge(index.merge('a.md' => text('intro', 'outro')), [change('a.md')], base: { 'a.md' => pair_md }))
      .to eq([])
  end

  it 'fails a group left with one block when another is removed whole' do
    problems = judge({ 'b.rb' => pair_rb }, [change(nil, from: 'a.md')], base: { 'a.md' => pair_md })

    expect(problems.map(&:class)).to eq([described_class::Lone])
    expect(places([problems.first.block])).to eq([['b.rb', 2]])
  end

  it 'still fails a change inside a block when the commit also adds a block to its group' do
    index = { 'a.md' => pair_md_edited, 'b.rb' => pair_rb, 'c.md' => third }

    problems = judge(index, [change('a.md'), change('c.md', from: nil)], base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to contain_exactly(['a.md', 2], ['c.md', 1])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'fails a group that loses one block whole and gains another, as a block moved and rewritten would' do
    moved = text('<!-- in-step: pair -->', 'rewritten', '<!-- /in-step: pair -->')

    problems = judge({ 'b.rb' => pair_rb, 'c.md' => moved }, [change(nil, from: 'a.md'), change('c.md', from: nil)],
                     base: { 'a.md' => pair_md })

    expect(places(problems.first.changed)).to eq([['c.md', 1]])
    expect(places(problems.first.unchanged)).to eq([['b.rb', 2]])
  end

  it 'fails one of two blocks with the same text changed, the other kept' do
    index = { 'a.md' => third.sub('one', 'ONE'), 'b.md' => third, 'c.md' => third }

    problems = judge(index, [change('a.md')], base: { 'a.md' => third })

    expect(places(problems.first.changed)).to eq([['a.md', 1]])
    expect(places(problems.first.unchanged)).to contain_exactly(['b.md', 1], ['c.md', 1])
  end

  it 'fails a block rewritten in its file to the text of one the commit removes elsewhere' do
    index = { 'a.md' => third, 'b.rb' => pair_rb, 'd.md' => pair_md }
    before = { 'a.md' => third.sub('one', 'old'), 'c.md' => third }

    problems = judge(index, [change('a.md'), change(nil, from: 'c.md')], base: before)

    expect(places(problems.first.changed)).to eq([['a.md', 1]])
    expect(places(problems.first.unchanged)).to contain_exactly(['b.rb', 2], ['d.md', 2])
  end

  context 'with a block that leaves with its content kept' do
    let(:base) { { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => third } }

    it 'names a block whose markers the commit removed as having left the group' do
      problems = judge(base.merge('a.md' => text('intro', 'one', 'two', 'outro')), [change('a.md')],
                       base: base.slice('a.md'))

      expect(problems.map(&:class)).to eq([described_class::OutOfStep])
      expect(places(problems.first.left)).to eq([['a.md', 2]])
      expect(places(problems.first.unchanged)).to contain_exactly(['b.rb', 2], ['c.md', 1])
      expect(problems.first.changed).to eq([])
    end

    it 'names a block a code fence now hides as having left the group' do
      fenced = text('```', '<!-- in-step: pair -->', 'one', '<!-- /in-step: pair -->', '```')

      problems = judge(base.merge('c.md' => fenced), [change('c.md')], base: base.slice('c.md'))

      expect(places(problems.first.left)).to eq([['c.md', 1]])
      expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 2], ['b.rb', 2])
    end

    it 'names a block whose file is renamed to a kind the check does not read as having left the group' do
      index = base.except('c.md').merge('c.txt' => third)

      problems = judge(index, [change('c.txt', from: 'c.md')], base: base.slice('c.md'))

      expect(places(problems.first.left)).to eq([['c.md', 1]])
    end

    it 'passes one of two blocks with the same text in a file removed whole, the other still marked' do
      index = base.merge('c.md' => "#{third}#{third}")
      before = base.merge('c.md' => "#{third}#{third}#{third}")

      expect(judge(index, [change('c.md')], base: before.slice('c.md'))).to eq([])
    end

    it 'takes the content as kept only at the start of a line' do
      index = base.merge('c.md' => text('someone', 'one more'))

      expect(judge(index, [change('c.md')], base: base.slice('c.md'))).to eq([])
    end
  end

  context 'with two blocks of a label back to back' do
    let(:block) { ->(*lines) { ['<!-- in-step: x -->', *lines, '<!-- /in-step: x -->'] } }
    let(:base) { { 'a.md' => text(*block.call('new'), *block.call('old')), 'b.md' => text(*block.call('old')) } }

    it 'passes the first removed whole' do
      expect(judge(base.merge('a.md' => text(*block.call('old'))), [change('a.md')], base: base.slice('a.md')))
        .to eq([])
    end

    it 'names the first as having left when its markers go but its content stays, unmarked' do
      problems = judge(base.merge('a.md' => text('new', *block.call('old'))), [change('a.md')],
                       base: base.slice('a.md'))

      expect(places(problems.first.left)).to eq([['a.md', 1]])
      expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 2], ['b.md', 1])
    end

    it 'passes the first removed whole above an empty one, and an empty one removed whole' do
      before = { 'a.md' => text(*block.call('gone'), *block.call, *block.call), 'b.md' => text(*block.call) }

      expect(judge(before.merge('a.md' => text(*block.call, *block.call)), [change('a.md')],
                   base: before.slice('a.md'))).to eq([])
      expect(judge(before.merge('a.md' => text(*block.call('gone'), *block.call)), [change('a.md')],
                   base: before.slice('a.md'))).to eq([])
    end

    it 'counts a block emptied of its content as changed, its markers kept' do
      problems = judge(base.merge('a.md' => text(*block.call, *block.call('old'))), [change('a.md')],
                       base: base.slice('a.md'))

      expect(places(problems.first.changed)).to eq([['a.md', 1]])
      expect(places(problems.first.unchanged)).to contain_exactly(['a.md', 3], ['b.md', 1])
    end
  end

  context "where a fault stopped HEAD's side of a changed file being read" do
    let(:base) { { 'a.md' => text('<!-- in-step: bad -->', *third.lines(chomp: true)) } }

    it 'counts a block whose text is new to its label as changed, as it may be an edit past the fault' do
      index = { 'a.md' => third.sub('one', 'ONE'), 'b.md' => third }

      problems = judge(index, [change('a.md')], base: base)

      expect(places(problems.first.changed)).to eq([['a.md', 1]])
      expect(places(problems.first.unchanged)).to eq([['b.md', 1]])
    end

    it 'passes every block of the label changed' do
      index = { 'a.md' => third.sub('one', 'ONE'), 'b.md' => third.sub('one', 'ONE') }

      expect(judge(index, [change('a.md'), change('b.md')], base: base.merge('b.md' => third))).to eq([])
    end
  end

  it 'fails a label that marks one block only, wherever it is in the index' do
    alone = text('<!-- in-step: alone -->', '<!-- /in-step: alone -->')
    index = { 'a.md' => pair_md, 'b.rb' => pair_rb, 'c.md' => alone }

    problems = judge(index, [change('a.md')], base: { 'a.md' => pair_md })

    expect(problems.map(&:class)).to eq([described_class::Lone])
    expect(places([problems.first.block])).to eq([['c.md', 1]])
  end

  it "passes on each file's marker faults" do
    index = { 'a.md' => text('<!-- in-step: open -->') }

    expect(judge(index, [change('a.md', from: nil)]).map(&:kind)).to eq([:unclosed])
  end
end
