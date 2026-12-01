# frozen_string_literal: true

module Do
  # Which lines of a Markdown body an inline span may cover, so GitHub may
  # show them as code or not at all: a code span, or inline HTML such as a
  # comment opened mid-line or a tag spread over lines, can run across the
  # line breaks of a paragraph.
  # https://spec.commonmark.org/0.31.2/#code-spans
  # https://spec.commonmark.org/0.31.2/#raw-html
  #
  # Within each run of lines neither blank nor hidden in a code or HTML
  # block, every line from the first holding a mark (a backtick, "<" or
  # ">") to the last is covered. Every real span lies within its paragraph,
  # and every paragraph within such a run, so no line GitHub shows as code
  # or hides as HTML is left uncovered.
  # Why not find spans as CommonMark does: headings, list items, thematic
  # breaks, HTML tags and autolinks all end or take precedence over a span,
  # and a backtick one of them uses up would pair with the wrong one, leaving
  # a line inside a real span uncovered. Covering too much is the safe side.
  module InlineSpans
    # A code span's backtick, and the brackets of inline HTML.
    MARKS = /[`<>]/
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
      marked = run.select { |line| MARKS.match?(line.text) }
      return [] if marked.empty?

      (marked.first.index..marked.last.index).to_a
    end

    private_class_method :runs, :gap?, :covered_in
  end
end
