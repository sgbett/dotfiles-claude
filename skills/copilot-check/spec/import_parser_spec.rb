# frozen_string_literal: true

require_relative '../lib/copilot_check/import_parser'

RSpec.describe CopilotCheck::ImportParser do
  def imports(text)
    described_class.imports(text)
  end

  it "takes each @ to the next whitespace Claude Code's pattern and Unicode both match, with every start of it " \
     'that ends before punctuation' do
    expect(imports("Read @docs/a.md\tfirst\n")).to eq(%w[docs/a.md docs docs/ docs/a docs/a.])
    expect(imports("x\u00A0@a.md\r@b.md\u3000@c.md\u2028@d.md\n").select { |path| path.end_with?('.md') })
      .to eq(%w[a.md b.md c.md d.md])
  end

  it 'reads "\ " as a space, cuts a path at "#", and takes absolute and home paths as written' do
    expect(imports("@my\\ notes.md @docs/guide.md#setup @/etc/x.md @~/.claude/y.md @#only\n"))
      .to include('my notes.md', 'docs/guide.md', '/etc/x.md', '~/.claude/y.md')
    expect(imports("@docs/guide.md#setup\n")).not_to include(match(/#/))
    expect(imports("@#only\n")).to eq([])
  end

  it 'finds an import where Markdown or HTML around it may end it, as Claude Code may' do
    {
      "Read @docs/a.md<br> now\n" => 'docs/a.md',
      "Read @docs/a.md<!-- why --> now\n" => 'docs/a.md',
      "see <span>@docs/a.md</span>\n" => 'docs/a.md',
      "@docs/a.md*x*\n" => 'docs/a.md',
      "@docs/a.md[x](y)\n" => 'docs/a.md',
      "@docs/a.md~~x~~\n" => 'docs/a.md',
      "@docs/a.mdhttps://x.y\n" => 'docs/a.md',
      "@docs/a.mdwww.x.y\n" => 'docs/a.md',
      "- `curl -d @fixtures/payload.json`\n" => 'fixtures/payload.json',
      "x \\\#@a.md\n" => 'a.md',
      "[@docs/a.md](x)\n" => 'docs/a.md',
      "user@host.com@docs/a.md\n" => 'docs/a.md',
      "<!-- c --> @docs/a<!-- x -->.md\n" => 'docs/a.md'
    }.each { |text, path| expect(imports(text)).to include(path), text.inspect }
  end

  it 'takes a path ending just past punctuation, as an email autolink after it ends it for Claude Code' do
    expect(imports("@docs/a.md;user@host.com\n")).to include('docs/a.md;', 'docs/a.md')
    expect(imports("@docs/a.md,user@host.com\n")).to include('docs/a.md,', 'docs/a.md')
  end

  it 'takes at most 4,096 bytes of a run, as no longer path can be opened' do
    run = "#{'a/' * 5000}b.md"

    paths = imports("@#{run}\n")

    expect([paths.map(&:bytesize).max, paths.length, paths.first]).to eq([4096, 4096, run.byteslice(0, 4096)])
  end

  it 'takes 4,096 bytes of a run that is mostly escaped spaces, each counting as the one space it stands for' do
    path = imports("@a#{'\\ ' * 6000}b.md\n").first

    expect([path.bytesize, path.count(' ')]).to eq([4096, 4095])
  end

  it 'counts candidates for each reading of a file, with its HTML comments and without them, apart' do
    text = "<!-- x -->\n#{Array.new(2500) { |index| "@a#{index}.md " }.join}\n"

    expect(imports(text).length).to eq(7500)
  end

  it 'gives up on a file whose runs give more than 10,000 candidates, as a line of @ does' do
    expect { imports("#{'@' * 4096}\n") }.to raise_error(described_class::TooManyCandidates)
    expect(imports("#{'@a.md ' * 1000}\n")).to eq(%w[a.md a a.])
  end

  it 'counts imports in fenced code blocks, code spans and HTML comments, which it never skips' do
    expect(imports("```\n@fenced.md\n```\nRun `cat @spanned.md -n`. <!-- @commented.md -->\n"))
      .to include('fenced.md', 'spanned.md', 'commented.md')
  end

  it 'gives each path once' do
    expect(imports("@a.md\n@a.md\n")).to eq(%w[a.md a a.])
  end
end
