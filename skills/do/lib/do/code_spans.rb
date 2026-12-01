# frozen_string_literal: true

module Do
  # Which lines of a Markdown body an inline code span may cover, so GitHub
  # may show them as code: a code span can run across the line breaks of a
  # paragraph. https://spec.commonmark.org/0.31.2/#code-spans
  #
  # Within each run of lines neither blank nor hidden in a code or HTML
  # block, every line from the first holding a backtick to the last is
  # covered. Every real span lies within its paragraph, and every paragraph
  # within such a run, so no line GitHub shows as code is left uncovered.
  # Why not find spans as CommonMark does: headings, list items, thematic
  # breaks, HTML tags and autolinks all end or take precedence over a span,
  # and a backtick one of them uses up would pair with the wrong one, leaving
  # a line inside a real span uncovered. Covering too much is the safe side.
  module CodeSpans
    BACKTICK = '`'
    # CommonMark's blank line holds only spaces and tabs; a form feed or a
    # vertical tab, which String#strip also takes, leaves a paragraph going.
    BLANK = /\A[ \t]*\z/

    module_function

    # The indices of +lines+ (BlockReader's BlockLines) a span may cover.
    def covered(lines)
      runs(lines).flat_map { |run| covered_in(run) }
    end

    def runs(lines)
      lines.slice_when { |line, following| gap?(line) != gap?(following) }.reject { |run| gap?(run.first) }
    end

    def gap?(line)
      !line.hidden.nil? || BLANK.match?(line.text)
    end

    def covered_in(run)
      ticked = run.select { |line| line.text.include?(BACKTICK) }
      return [] if ticked.empty?

      (ticked.first.index..ticked.last.index).to_a
    end

    private_class_method :runs, :gap?, :covered_in
  end
end
