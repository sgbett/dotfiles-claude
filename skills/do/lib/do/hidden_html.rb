# frozen_string_literal: true

module Do
  # The lines of a Markdown body that an HTML comment, or an element whose
  # content HTML reads as raw text, runs across: from its opener to its
  # closer, or to the end of the body when it has none. GitHub shows
  # nothing of them as Markdown, whatever block structure CommonMark gives
  # the lines, as an HTML block that opens "<div><!--" and ends at a blank
  # line leaves the comment running on past it.
  # https://html.spec.whatwg.org/multipage/parsing.html#parsing-main-rawtext
  #
  # Every opener counts, though one inside a comment or a code span opens
  # nothing, and its closer is the first after it: covering too much is the
  # safe side. Only a line BlockReader hides as code is passed over, as
  # GitHub escapes its text.
  module HiddenHtml
    RAW_TEXT = %w[script style textarea title xmp plaintext noscript iframe noembed noframes].freeze
    OPENER = %r{<!--|<(#{RAW_TEXT.join('|')})(?=[\s>/]|\z)}i
    COMMENT_CLOSER = '-->'
    # HTML gives plaintext no end tag: once open, it runs to the end.
    ENDLESS = 'plaintext'

    module_function

    # The indices of +lines+ (BlockReader's BlockLines) a comment or
    # raw-text element covers.
    def covered(lines)
      shown = lines.reject { |line| line.hidden == :code }
      spans = spans(shown.map(&:text).join("\n"))
      line_ranges(shown).filter_map do |index, start, finish|
        index if spans.any? { |first, last| first <= finish && last >= start }
      end
    end

    # Each comment or raw-text element in +text+, as the offsets of its
    # opener and of where it ends.
    def spans(text)
      text.to_enum(:scan, OPENER).map { Regexp.last_match }.map { |match| [match.begin(0), close(text, match)] }
    end

    # The offset in +text+ where +match+'s comment or element ends.
    def close(text, match)
      name = match[1]&.downcase
      closer = name.nil? ? COMMENT_CLOSER : %r{</#{name}}i
      found = text.index(closer, match.end(0)) unless name == ENDLESS
      found || text.length
    end

    # Each line's index, and the offsets of its first and last characters
    # in the text the lines make, joined by line breaks.
    def line_ranges(lines)
      offset = 0
      lines.map do |line|
        start = offset
        offset += line.text.length + 1
        [line.index, start, offset - 1]
      end
    end

    private_class_method :spans, :close, :line_ranges
  end
end
