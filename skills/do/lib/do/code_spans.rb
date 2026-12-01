# frozen_string_literal: true

module Do
  # Which lines of a Markdown body an inline code span covers, so GitHub
  # shows them as code: a code span can run across the line breaks of a
  # paragraph. Spans are found as CommonMark finds them: a backtick run
  # opens one, the next run of exactly its length closes it, and a run with
  # no such closer is literal; a backslash escapes a backtick outside a
  # span, and is literal inside one.
  # https://spec.commonmark.org/0.31.2/#code-spans
  #
  # Every run of lines neither blank nor hidden in a code or HTML block is
  # read as one paragraph, though a heading or a list item may end one
  # sooner, and HTML tags and autolinks, which take precedence over a span,
  # are not read: either way it finds a span where GitHub may find none,
  # leaving a line covered rather than one GitHub shows as code uncovered.
  module CodeSpans
    BACKTICK = '`'
    BACKSLASH = '\\'
    BACKTICK_RUN = /`+/

    module_function

    # The indices of +lines+ (BlockReader's BlockLines) a span covers.
    def covered(lines)
      paragraphs(lines).flat_map { |paragraph| covered_in(paragraph) }
    end

    def paragraphs(lines)
      lines.slice_when { |line, following| gap?(line) != gap?(following) }.reject { |run| gap?(run.first) }
    end

    def gap?(line)
      !line.hidden.nil? || line.text.strip.empty?
    end

    # The indices of +paragraph+'s lines any span overlaps.
    def covered_in(paragraph)
      ranges = line_ranges(paragraph)
      spans(paragraph.map(&:text).join("\n")).flat_map do |first, last|
        ranges.filter_map { |index, start, finish| index if first <= finish && last >= start }
      end.uniq
    end

    # Each line's index, and the offsets of its first and last characters
    # in the paragraph's text.
    def line_ranges(paragraph)
      offset = 0
      paragraph.map do |line|
        start = offset
        offset += line.text.length + 1
        [line.index, start, offset - 2]
      end
    end

    # Each span of +text+ as the offsets of its first and last backticks.
    def spans(text)
      spans = []
      position = 0
      position = step(text, position, spans) while position < text.length
      spans
    end

    # Where scanning +text+ goes on after +position+, adding any span that
    # opens there to +spans+.
    def step(text, position, spans)
      return position + 2 if text[position] == BACKSLASH
      return position + 1 unless text[position] == BACKTICK

      length = text[position..][BACKTICK_RUN].length
      closer = closer(text, position + length, length)
      return position + length unless closer

      spans << [position, closer + length - 1]
      closer + length
    end

    # Where the next run of exactly +length+ backticks after +from+ starts,
    # or nil.
    def closer(text, from, length)
      while (match = BACKTICK_RUN.match(text, from))
        return match.begin(0) if match[0].length == length

        from = match.end(0)
      end
    end

    private_class_method :paragraphs, :gap?, :covered_in, :line_ranges, :spans, :step, :closer
  end
end
