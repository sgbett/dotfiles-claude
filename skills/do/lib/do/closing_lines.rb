# frozen_string_literal: true

require_relative 'block_reader'
require_relative 'ledger_edits'
require_relative 'hidden_html'

module Do
  # The closing lines record manages in a pull request's body: whole lines
  # reading exactly "Closes #N", their line ending aside, for an N it is
  # given, each in a paragraph of nothing but such lines, for any number,
  # and outside any comment or raw-text element (HiddenHtml). A line that shares its paragraph with anything else may
  # sit in a code span, inline HTML, a link's title or an image's alt text,
  # where GitHub shows it rather than acting on it; record writes its own
  # lines as a paragraph of their own, so never needs to read one there.
  # Any other line, such as "Fixes #N", "closes #N" or "Closes #N.", is the
  # author's own and never changes.
  class ClosingLines
    CLOSING_LINE = /\ACloses #[1-9][0-9]*\z/
    # CommonMark's blank line holds only spaces and tabs; a form feed or a
    # vertical tab, which String#strip also takes, leaves a paragraph going.
    BLANK = /\A[ \t]*\z/

    def self.line(number)
      "Closes ##{number}"
    end

    # +numbers+ are those whose lines it manages.
    def initialize(body, numbers)
      @body = body
      @numbers = numbers
      @blocks = BlockReader.read(body)
      wanted = numbers.to_h { |number| [self.class.line(number), number] }
      @managed = closing_paragraph_lines.filter_map do |line|
        number = wanted[line.text]
        [line.index, number] if number
      end
    end

    # The lines, counting from 1, with a carriage return that ends no line:
    # GitHub reads one as a line break, so a line holding one may not be
    # the line it reads as here.
    def carriage_returns
      @blocks.select { |line| line.text.include?(BlockReader::CARRIAGE_RETURN) }.map { |line| line.index + 1 }
    end

    # The numbers with a line, each once, in the body's order.
    def numbers
      @managed.map(&:last).uniq
    end

    # The body with every line for a number in +remove+ taken out and one
    # for each of +add+ put in, in the body's own line endings, where the
    # first of its lines was, or else at the end as a paragraph of its own;
    # every other byte as it was.
    def edit(add:, remove:)
      additions = add.map { |number| self.class.line(number) }
      return appended(additions) if @managed.empty?

      lines = @body.lines
      @managed.reverse_each { |index, number| lines.delete_at(index) if remove.include?(number) }
      lines.insert(@managed.first.first, *additions.map { |line| "#{line}#{LedgerEdits.newline(@body)}" })
      lines.join
    end

    # Whether +after+, an edit of the body, has exactly the lines it should:
    # those it had, less +remove+, and +add+. A line added after a code
    # fence, HTML block or comment the body leaves open would be hidden in
    # it, and a line taken out could change what such a block holds.
    def edited?(after, add:, remove:)
      ClosingLines.new(after, @numbers).numbers.sort == ((numbers - remove) | add).sort
    end

    private

    # The lines of every paragraph made of closing lines alone, outside any
    # comment or raw-text element.
    def closing_paragraph_lines
      hidden = HiddenHtml.covered(@blocks)
      paragraphs.select { |run| run.all? { |line| CLOSING_LINE.match?(line.text) } }
                .flatten.reject { |line| hidden.include?(line.index) }
    end

    # Each run of lines neither blank nor hidden in a code or HTML block.
    def paragraphs
      @blocks.slice_when { |line, following| gap?(line) != gap?(following) }.reject { |run| gap?(run.first) }
    end

    def gap?(line)
      !line.hidden.nil? || BLANK.match?(line.text)
    end

    def appended(additions)
      return @body if additions.empty?

      LedgerEdits.append(@body, additions.join(LedgerEdits.newline(@body)))
    end
  end
end
