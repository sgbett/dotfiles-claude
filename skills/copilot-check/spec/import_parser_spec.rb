# frozen_string_literal: true

require_relative '../lib/copilot_check/import_parser'

RSpec.describe CopilotCheck::ImportParser do
  def imports(text)
    described_class.imports(text)
  end

  it "takes each @ to the next whitespace Claude Code's pattern and Unicode both match, with every start of it " \
     'that ends before punctuation' do
    expect(imports("Read @docs/a.md\tfirst\n")).to eq(%w[docs/a.md docs docs/a])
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

  it 'counts imports in fenced code blocks, code spans and HTML comments, which it never skips' do
    expect(imports("```\n@fenced.md\n```\nRun `cat @spanned.md -n`. <!-- @commented.md -->\n"))
      .to include('fenced.md', 'spanned.md', 'commented.md')
  end

  it 'gives each path once' do
    expect(imports("@a.md\n@a.md\n")).to eq(%w[a.md a])
  end
end
