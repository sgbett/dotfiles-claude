# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/markers'

# Marker lines are built from quoted strings, never a heredoc, so that this
# file holds no line the hook would read as a Ruby marker.
RSpec.describe RepoConsistency::InStep::Markers do
  def text(*lines)
    lines.map { |line| "#{line}\n" }.join
  end

  def blocks(path, *lines)
    parse = described_class.parse(path, text(*lines))
    expect(parse.faults).to eq([])
    parse.blocks.map { |block| block.to_h.values_at(:label, :path, :first_line, :last_line) }
  end

  def fault(path, *lines)
    parse = described_class.parse(path, text(*lines))
    expect(parse.faults.length).to eq(1)
    parse.faults.first.to_h.values_at(:kind, :line, :label, :open_label)
  end

  it 'marks Markdown and Ruby files, and no other kind' do
    expect(%w[a.md docs/b.md c.rb].map { |path| described_class.marked?(path) }).to eq([true, true, true])
    expect(['a.txt', 'a.mdx', 'Rakefile', nil].map { |path| described_class.marked?(path) }).to eq([false] * 4)
  end

  it "reads Markdown's blocks, each from its opening marker's line to its closing one's" do
    expect(blocks('a.md', 'intro', '<!-- in-step: rails -->', 'body', '<!-- /in-step: rails -->',
                  '  <!--in-step:x-2-->  ', '<!-- /in-step: x-2 -->'))
      .to eq([['rails', 'a.md', 2, 4], ['x-2', 'a.md', 5, 6]])
  end

  it "reads Ruby's blocks from comments on lines of their own" do
    expect(blocks('lib/a.rb', 'module A', '  # in-step: files', '  FILES = [].freeze', '  # /in-step: files', 'end'))
      .to eq([['files', 'lib/a.rb', 2, 4]])
  end

  it 'takes no marker from a fenced code block, inline code or a line with other text on it' do
    expect(blocks('a.md', '```markdown', '<!-- in-step: shown -->', '```', '~~~', '<!-- /in-step: shown -->', '~~~',
                  '`<!-- in-step: quoted -->`', 'See <!-- in-step: prose --> here.')).to eq([])
  end

  it 'takes no Markdown marker indented four spaces or more, which is code, as a fence so indented in a list is' do
    expect(blocks('a.md', '- step:', '', '    ```markdown', '    <!-- in-step: shown -->', '    ```', '',
                  '        <!-- in-step: code -->', "\t<!-- in-step: tabbed -->")).to eq([])
    expect(blocks('a.md', '   <!-- in-step: a -->', '   <!-- /in-step: a -->')).to eq([['a', 'a.md', 1, 2]])
  end

  it "reads a Ruby marker's text in Markdown, and a Markdown marker's in Ruby, as nothing" do
    expect(blocks('a.md', '# in-step: heading')).to eq([])
    expect(blocks('a.rb', '<!-- in-step: comment -->', "x = '# in-step: string'")).to eq([])
  end

  it 'fails a block left open, naming the line that opened it' do
    expect(fault('a.md', 'x', '<!-- in-step: open -->', 'y')).to eq([:unclosed, 2, 'open', nil])
  end

  it 'fails a block opened inside another' do
    expect(fault('a.rb', '# in-step: outer', '# in-step: inner', '# /in-step: inner', '# /in-step: outer'))
      .to eq([:nested, 2, 'inner', 'outer'])
  end

  it 'fails a close naming another block, or none being open' do
    expect(fault('a.md', '<!-- in-step: one -->', '<!-- /in-step: two -->')).to eq([:mismatched, 2, 'two', 'one'])
    expect(fault('a.md', '<!-- /in-step: one -->')).to eq([:mismatched, 1, 'one', nil])
  end

  it 'fails a line that starts like a marker but does not read as one, rather than skipping it' do
    expect(fault('a.md', '<!-- in-step: Rails -->')).to eq([:malformed, 1, nil, nil])
    expect(fault('a.rb', '# in-step: two words')).to eq([:malformed, 1, nil, nil])
  end

  it 'fails a near miss of the token as malformed rather than passing it unread' do
    ['<!-- instep: x -->', '<!-- in-step : x -->', '<!-- In-Step: x -->', '<!-- in_step: x -->',
     '<!-- / in-step: x -->'].each do |line|
      expect(fault('a.md', line)).to eq([:malformed, 1, nil, nil]), line
    end
    expect(fault('a.rb', '# InStep: x')).to eq([:malformed, 1, nil, nil])
  end

  it 'fails a Markdown fence left open over a line shaped like a marker, naming the line that opened it' do
    expect(fault('a.md', '<!-- in-step: a -->', 'x', '```', '<!-- /in-step: a -->'))
      .to eq([:unclosed_fence, 3, nil, 'a'])
    expect(fault('a.md', 'x', '~~~', 'y', '<!-- in-step: Bad')).to eq([:unclosed_fence, 2, nil, nil])
  end

  it 'reads a fence left open over no marker, or a closed one over one, as no fault' do
    expect(blocks('a.md', '<!-- in-step: a -->', '<!-- /in-step: a -->', '```', 'code')).to eq([['a', 'a.md', 1, 2]])
    expect(blocks('a.md', '```', '<!-- in-step: shown -->', '```', '```ruby', '# in-step: x')).to eq([])
  end

  it 'stops at the first fault, keeping the blocks before it' do
    parse = described_class.parse('a.md', text('<!-- in-step: a -->', '<!-- /in-step: a -->', '<!-- in-step: b -->',
                                               '<!-- in-step: c -->', '<!-- /in-step: d -->'))

    expect(parse.blocks.map(&:label)).to eq(['a'])
    expect(parse.faults.map(&:kind)).to eq([:nested])
  end
end
