# frozen_string_literal: true

require_relative '../lib/do/closing_lines'

RSpec.describe Do::ClosingLines do
  def lines(body, numbers = [24, 31])
    described_class.new(body, numbers)
  end

  describe '#numbers' do
    it 'finds each managed line once, in the order the body gives them, a final one without a line ending too' do
      expect(lines("Summary\n\nCloses #31\nCloses #24\nCloses #31\r\nCloses #24").numbers).to eq([31, 24])
    end

    it 'leaves alone every line that is not exactly one of its own, however close' do
      body = ["Closes #99\n", "Fixes #24\n", "closes #24\n", "CLOSES #24\n", "Closes #024\n", " Closes #24\n",
              "Closes #24 \n", "Closes #24.\n", "Closes  #24\n", "Closes sgbett/dotfiles-claude#24\n",
              "- Closes #24\n", "> Closes #24\n", "Closes #24\r\r\n"].join

      expect(lines(body).numbers).to eq([])
    end

    it 'leaves alone a line an inline code span covers, across the line breaks of its paragraph' do
      ["Example: `\nCloses #24\n`\n", "``a ` b\nCloses #24\nc``\n", "`one\nCloses #24`\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body
      end
    end

    it 'takes a line with no backtick after it in its paragraph, or one a blank line parts from the backticks' do
      ["A `x` and ``y``\nCloses #24\n", "`a\n\nCloses #24\n`\n"].each do |body|
        expect(lines(body).numbers).to eq([24]), body
      end
    end

    it 'leaves alone a line between backticks in one paragraph, though CommonMark would pair none across it' do
      ["a ``` b\nCloses #24\n`\n", "\\`x\nCloses #24\n`\n", "# Heading `\n`code\nCloses #24\n`\n",
       "Example: `\n\f\nCloses #24\n`\n", "Example: `\n\v\nCloses #24\n`\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body
      end
    end

    it 'leaves alone a line inline HTML covers: a comment opened mid-line, or a tag spread over lines' do
      ["Summary <!--\nCloses #24\n-->\n", "Text <span title=\"\nCloses #24\n\">x</span>\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body
      end
    end

    it 'takes a line after inline HTML closed on an earlier line, or in a paragraph of its own' do
      ["A <b>bold</b> word\nCloses #24\n", "Ask <NAME> to review.\n\nCloses #24\n"].each do |body|
        expect(lines(body).numbers).to eq([24]), body
      end
    end

    it 'leaves alone a line GitHub shows inside a code fence or an HTML block, rather than acting on it' do
      body = "```\nCloses #24\n```\n\n<details>\nCloses #31\n</details>\n\n<!--\nCloses #24\n-->\n"

      expect(lines(body).numbers).to eq([])
    end
  end

  describe '#edit' do
    it 'takes out every line for a number removed, duplicates included, and nothing else' do
      body = "Summary\n\nCloses #31\nCloses #24\nFixes #24\nCloses #24\n"

      expect(lines(body).edit(add: [], remove: [24])).to eq("Summary\n\nCloses #31\nFixes #24\n")
    end

    it "puts lines added where the first managed line was, in the body's own line endings" do
      body = "Summary\r\n\r\nCloses #24\r\nTrailer\r\n"

      expect(lines(body).edit(add: [31], remove: [])).to eq("Summary\r\n\r\nCloses #31\r\nCloses #24\r\nTrailer\r\n")
      expect(lines(body).edit(add: [31], remove: [24])).to eq("Summary\r\n\r\nCloses #31\r\nTrailer\r\n")
    end

    it 'appends lines added after a blank line when the body has none of its own, even an empty body' do
      expect(lines('- [x] Tested').edit(add: [31, 24], remove: [])).to eq("- [x] Tested\n\nCloses #31\nCloses #24\n")
      expect(lines("Summary\r\n\r\n").edit(add: [24], remove: [])).to eq("Summary\r\n\r\nCloses #24\r\n")
      expect(lines('').edit(add: [24], remove: [])).to eq("Closes #24\n")
    end

    it 'keeps every byte outside the lines it changes, a CRLF body, a final line without an ending and a fenced ' \
       'line included' do
      body = "Summary\r\n```\r\nCloses #24\r\n```\r\nCloses #24\r\nTrailer \t\r\nCloses #31"

      expect(lines(body).edit(add: [], remove: [24]))
        .to eq("Summary\r\n```\r\nCloses #24\r\n```\r\nTrailer \t\r\nCloses #31")
    end

    it 'gives the body back unchanged when there is nothing to add or remove' do
      ["Closes #24\n", 'No lines.'].each do |body|
        expect(lines(body).edit(add: [], remove: [])).to eq(body)
      end
    end
  end
end
