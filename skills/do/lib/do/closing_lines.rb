# frozen_string_literal: true

require_relative 'block_reader'
require_relative 'ledger_edits'

module Do
  # The closing lines record manages in a pull request's body: whole lines
  # reading exactly "Closes #N", their line ending aside, for an N it is
  # given, outside the code and HTML blocks where GitHub shows a line rather
  # than acting on it. Any other line, such as "Fixes #N", "closes #N" or
  # "Closes #N.", is the author's own and never changes.
  class ClosingLines
    def self.line(number)
      "Closes ##{number}"
    end

    # +numbers+ are those whose lines it manages.
    def initialize(body, numbers)
      @body = body
      wanted = numbers.to_h { |number| [self.class.line(number), number] }
      hidden = BlockReader.read(body).map(&:hidden)
      @managed = body.lines.each_with_index.filter_map do |line, index|
        number = wanted[line.sub(LedgerEdits::LINE_ENDING, '')]
        [index, number] if number && hidden[index].nil?
      end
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

    private

    def appended(additions)
      return @body if additions.empty?

      LedgerEdits.append(@body, additions.join(LedgerEdits.newline(@body)))
    end
  end
end
