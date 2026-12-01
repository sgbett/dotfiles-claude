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

    it 'takes only lines in a paragraph of closing lines alone, whatever their numbers' do
      expect(lines("Summary\n\nCloses #99\nCloses #24\nCloses #31\n\nFixes #24\n").numbers).to eq([24, 31])
    end

    it 'leaves alone a line that shares its paragraph with anything else, which may hide it from GitHub' do
      ["Some text\nCloses #24\n", "Closes #24\nSome text\n", "Closes #24\nFixes #31\n", "Closes #24\nCloses #024\n",
       "[a](https://e.com \"t\nCloses #24\n\")", "![alt\nCloses #24\n](x.png)",
       "[x]: https://e.com \"t\nCloses #24\n\"", "Example: `\nCloses #24\n`\n", "Example: `\n\f\nCloses #24\n`\n",
       "Summary <!--\nCloses #24\n-->\n", "Text <span title=\"\nCloses #24\n\">x</span>\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body.inspect
      end
    end

    it 'leaves alone every line a comment or raw-text element runs across, closed or not, as GitHub shows none' do
      ["<div><!--\n\nCloses #24\n\n-->\n", "<script>\n\nCloses #24\n",
       "x <TEXTAREA\n\nCloses #24\n\n</textarea>\n", "<plaintext>\n\nCloses #24\n\n</plaintext>\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body.inspect
      end
    end

    it 'leaves alone a line after a closer Markdown escapes, outside an HTML block, as closing nothing' do
      ["x <script>a</script>\n\nCloses #24\n", "<div><!--\n\nfoo -->\n\nCloses #24\n",
       "<div><!--\n\n`-->`\n\nCloses #24\n", "<div><textarea>\n\n`</textarea>`\n\nCloses #24\n",
       "<div><textarea>\n\n</textareax>\n\nCloses #24\n", "<div><style>\n\n</styles>\n\nCloses #24\n",
       "<div><textarea>\n</textarea\v>\n\nCloses #24\n"].each do |body|
        expect(lines(body).numbers).to eq([]), body.inspect
      end
    end

    it 'takes a line after a comment or element closed in an HTML block before it, or one quoted in a code fence' do
      ["<!-- note -->\n\nCloses #24\n", "<div><script>a</script></div>\n\nCloses #24\n", "x <scripts\n\nCloses #24\n",
       "<div><textarea>\n</textarea >\n\nCloses #24\n", "Summary: handles `<!-- x` lines.\n\nCloses #24\n",
       "Notes <!--\n\nCloses #24\n",
       "```\n<!--\n```\n\nCloses #24\n", "Closes #24\n\n<!--\n"].each do |body|
        expect(lines(body).numbers).to eq([24]), body.inspect
      end
    end

    it 'leaves alone a line GitHub shows inside a code fence or an HTML block, rather than acting on it' do
      body = "```\nCloses #24\n```\n\n<details>\nCloses #31\n</details>\n\n<!--\nCloses #24\n-->\n"

      expect(lines(body).numbers).to eq([])
    end
  end

  describe '#edit' do
    it 'takes out every line for a number removed, duplicates included, and nothing else' do
      body = "Summary\n\nCloses #31\nCloses #24\n\nFixes #24\n\nCloses #24\n"

      expect(lines(body).edit(add: [], remove: [24])).to eq("Summary\n\nCloses #31\n\nFixes #24\n\n")
    end

    it "puts lines added where the first managed line was, in the body's own line endings" do
      body = "Summary\r\n\r\nCloses #24\r\n\r\nTrailer\r\n"

      expect(lines(body).edit(add: [31], remove: []))
        .to eq("Summary\r\n\r\nCloses #31\r\nCloses #24\r\n\r\nTrailer\r\n")
      expect(lines(body).edit(add: [31], remove: [24])).to eq("Summary\r\n\r\nCloses #31\r\n\r\nTrailer\r\n")
    end

    it 'appends lines added after a blank line when the body has none of its own, even an empty body' do
      expect(lines('- [x] Tested').edit(add: [31, 24], remove: [])).to eq("- [x] Tested\n\nCloses #31\nCloses #24\n")
      expect(lines("Summary\r\n\r\n").edit(add: [24], remove: [])).to eq("Summary\r\n\r\nCloses #24\r\n")
      expect(lines('').edit(add: [24], remove: [])).to eq("Closes #24\n")
    end

    it 'keeps every byte outside the lines it changes, a CRLF body, a final line without an ending and a fenced ' \
       'line included' do
      body = "Summary\r\n```\r\nCloses #24\r\n```\r\nCloses #24\r\n \t\r\nCloses #31"

      expect(lines(body).edit(add: [], remove: [24]))
        .to eq("Summary\r\n```\r\nCloses #24\r\n```\r\n \t\r\nCloses #31")
    end

    it 'gives the body back unchanged when there is nothing to add or remove' do
      ["Closes #24\n", 'No lines.'].each do |body|
        expect(lines(body).edit(add: [], remove: [])).to eq(body)
      end
    end
  end
end
