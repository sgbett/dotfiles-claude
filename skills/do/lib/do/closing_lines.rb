# frozen_string_literal: true

require_relative 'block_reader'
require_relative 'inline_spans'
require_relative 'ledger_edits'

module Do
  # The closing lines record manages in a pull request's body: whole lines
  # reading exactly "Closes #N", their line ending aside, for an N it is
  # given, outside the code and HTML blocks, and the code spans and inline
  # HTML (InlineSpans), where GitHub shows a line as code, or not at all,
  # rather than acting on it. Any other line, such as "Fixes #N", "closes
  # #N" or "Closes #N.", is the author's own and never changes.
  class ClosingLines
    def self.line(number)
      "Closes ##{number}"
    end

    # +numbers+ are those whose lines it manages.
    def initialize(body, numbers)
      @body = body
      @numbers = numbers
      @blocks = BlockReader.read(body)
      wanted = numbers.to_h { |number| [self.class.line(number), number] }
      skipped = not_acted_on
      @managed = body.lines.each_with_index.filter_map do |line, index|
        number = wanted[line.sub(LedgerEdits::LINE_ENDING, '')]
        [index, number] if number && !skipped.include?(index)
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
    # fence or HTML block the body leaves open would be hidden in it, and a
    # line taken out could change what such a block holds.
    def edited?(after, add:, remove:)
      ClosingLines.new(after, @numbers).numbers.sort == ((numbers - remove) | add).sort
    end

    private

    def not_acted_on
      @blocks.reject { |line| line.hidden.nil? }.map(&:index) | InlineSpans.covered(@blocks)
    end

    def appended(additions)
      return @body if additions.empty?

      LedgerEdits.append(@body, additions.join(LedgerEdits.newline(@body)))
    end
  end
end
