# frozen_string_literal: true

require_relative '../lib/copilot_check/import_parser'

RSpec.describe CopilotCheck::ImportParser do
  def imports(text)
    described_class.imports(text)
  end

  it "takes @path at a line's start or after any whitespace Claude Code's pattern matches, to the next" do
    text = "@a.md and\t@b/c.md\n @nbsp.md 　@wide.md @separated.md\n﻿@bom.md\r\n@crlf.md\r\n"

    expect(imports(text)).to eq(%w[a.md b/c.md nbsp.md wide.md separated.md bom.md crlf.md])
  end

  it 'reads "\ " as a space in a path, and takes absolute, home and quoted paths as written' do
    expect(imports("@my\\ notes.md @/etc/x.md @~/.claude/y.md @\"quoted.md\"\n"))
      .to eq(['my notes.md', '/etc/x.md', '~/.claude/y.md', '"quoted.md"'])
  end

  it 'takes no email address or other @ inside a word for an import' do
    expect(imports("Mail simon@example.com or ask user@host about it.\n")).to eq([])
  end

  it 'takes an import straight after an inline element, as Claude Code may match text between elements apart' do
    expect(imports("**bold**@a.md _em_@b.md [link](x)@c.md\n")).to eq(%w[a.md b.md c.md])
  end

  it 'skips a fenced code block, of backticks or tildes, but not a fence that nothing closes' do
    text = "```ruby\n@a.md\n```\n~~~~\n@b.md\n~~~\n@c.md\n~~~~\n@d.md\n```\n@e.md\n"

    expect(imports(text)).to eq(%w[d.md e.md])
  end

  it 'counts imports in an HTML comment, and takes no fence inside one, or inside another HTML block' do
    text = "<!-- @a.md -->\n<!--\n```\n-->\n@b.md\n<details>\n```\n</details>\n\n@c.md\n```\n"

    expect(imports(text)).to eq(%w[a.md b.md c.md])
  end

  it 'skips a code span whose backticks pair up on its line, with no escape or tag about it' do
    expect(imports("`@a.md` and ``x ` @b.md`` but @c.md\n")).to eq(%w[c.md])
  end

  it "skips no code span in a paragraph where one may start or end otherwise than its line's backticks say" do
    {
      "`a\nb` @x.md `c`\n" => %w[x.md],
      "\\`a` @x.md `\n" => %w[x.md],
      "<span title=\"`\"> @x.md <span title=\"`\">\n" => %w[x.md],
      "| `a | @x.md | b` |\n" => %w[x.md],
      "<div>\n`cat @x.md -n`\n</div>\n" => %w[x.md]
    }.each { |text, expected| expect(imports(text)).to eq(expected), text.inspect }
  end

  it 'still skips the code spans of a paragraph after a blank line ends an uncertain one' do
    expect(imports("`open\n\n`@a.md` @b.md\n")).to eq(%w[b.md])
  end

  it 'gives a path once for each time it is imported' do
    expect(imports("@a.md\n@a.md\n")).to eq(%w[a.md a.md])
  end
end
