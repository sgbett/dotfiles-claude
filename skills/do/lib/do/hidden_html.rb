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
  # nothing, while a closer counts only on a line BlockReader hides as an
  # HTML block: anywhere else Markdown escapes it ("--&gt;"), so it closes
  # nothing. Covering too much is the safe side. A line hidden as code is
  # passed over, as GitHub escapes its text.
  module HiddenHtml
    RAW_TEXT = %w[script style textarea title xmp plaintext noscript iframe noembed noframes].freeze
    # HTML ends a tag name at a tab, line feed, form feed, carriage return,
    # space, "/" or ">" (not a vertical tab, which \s takes); a line break
    # ends a line here.
    NAME_END = '(?=[\t\n\f\r />]|\z)'
    OPENER = /<!--|<(#{RAW_TEXT.join('|')})#{NAME_END}/i
    COMMENT_CLOSER = '-->'
    # HTML gives plaintext no end tag: once open, it runs to the end.
    ENDLESS = 'plaintext'

    module_function

    # The indices of +lines+ (BlockReader's BlockLines) a comment or
    # raw-text element covers.
    def covered(lines)
      open = nil
      lines.reject { |line| line.hidden == :code }.filter_map do |line|
        covered = !open.nil?
        open, opened = scan(line, open)
        line.index if covered || opened
      end
    end

    # What is open at the end of +line+, given +open+ at its start (nil,
    # or the closer awaited), and whether anything opened on it.
    def scan(line, open)
      position = 0
      opened = false
      while position
        open, position, started = open ? close(line, open, position) : opening(line, position)
        opened ||= started
      end
      [open, opened]
    end

    # +open+ closed on +line+ at or after +position+, where the line is an
    # HTML block's: nil and where scanning goes on, else +open+ and nil.
    def close(line, open, position)
      found = line.text.index(open, position) if html_block?(line)
      found ? [nil, found, false] : [open, nil, false]
    end

    # The next opener on +line+ at or after +position+: its closer, where
    # scanning goes on and true, else nil, nil and false.
    # A comment opener counts only in an HTML block: in a paragraph it is
    # inline HTML, whole within that paragraph or else literal text, and a
    # managed line has a paragraph of its own. A raw-text element opened
    # inline runs on regardless, so its opener counts anywhere.
    def opening(line, position)
      match = OPENER.match(line.text, position)
      match = OPENER.match(line.text, match.end(0)) while match && match[1].nil? && !html_block?(line)
      match ? [closer(match), match.end(0), true] : [nil, nil, false]
    end

    # Whether BlockReader hides +line+ as part of an HTML block, of any
    # kind, rather than as code or not at all.
    def html_block?(line)
      !line.hidden.nil? && line.hidden != :code
    end

    # What closes +match+'s comment or element; one that nothing closes
    # waits for a closer no text holds.
    def closer(match)
      name = match[1]&.downcase
      return COMMENT_CLOSER if name.nil?
      return /(?!)/ if name == ENDLESS

      %r{</#{name}#{NAME_END}}i
    end

    private_class_method :scan, :close, :opening, :html_block?, :closer
  end
end
