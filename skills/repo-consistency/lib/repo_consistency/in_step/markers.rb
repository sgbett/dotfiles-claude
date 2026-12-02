# frozen_string_literal: true

module RepoConsistency
  module InStep
    # A labelled block, from its opening marker's line to its closing one's,
    # both included, so that a change to a marker is a change to the block.
    # +text+ is those lines as the file holds them, line endings included.
    Block = Struct.new(:label, :path, :first_line, :last_line, :text, keyword_init: true) do
      def overlaps?(ranges)
        ranges.any? { |range| range.first <= last_line && first_line <= range.last }
      end

      # Whether +ranges+ cover every line of the block, its markers included.
      def within?(ranges)
        (first_line..last_line).all? { |line| ranges.any? { |range| range.cover?(line) } }
      end

      # Whether +deleted+, the lines a change removes on HEAD's side, take the
      # block out whole. Only its content must be among them: git may keep a
      # marker of the block and delete the like one of a neighbour under its
      # label instead. An empty block has no content to show which, so both
      # its markers must be among them.
      def removed_by?(deleted)
        content = (first_line + 1)..(last_line - 1)
        return within?(deleted) if content.none?

        content.all? { |line| deleted.any? { |range| range.cover?(line) } }
      end

      # Whether +ranges+ cover either of the block's markers.
      def marker_within?(ranges)
        ranges.any? { |range| range.cover?(first_line) || range.cover?(last_line) }
      end
    end

    # A marker that leaves a file's blocks unreadable: +kind+ is :unclosed,
    # :nested, :mismatched or :malformed, or :unclosed_fence for a Markdown
    # fence left open over a line shaped like a marker; +open_label+ is the
    # block open at +line+, if any.
    Fault = Struct.new(:kind, :path, :line, :label, :open_label, keyword_init: true)

    # The blocks a file marks, read from its text alone. The comment style
    # follows the extension, and a file of any other kind marks nothing. In
    # Markdown, a marker must be a line of its own outside a fenced code block,
    # indented three spaces at most as a fence is, so one quoted in a fence,
    # in an indented code block or in inline code is not taken for a real one.
    class Markers
      # An extended regular expression, for git grep with -i, that matches
      # every candidate line of either style, so that no file holding one goes
      # unread.
      TOKEN = '(<!--|#)[[:space:]]*/?[[:space:]]*in[-_]?step[[:space:]]*:'
      Style = Struct.new(:marker, :candidate, keyword_init: true)
      # A candidate takes the token's near misses, in any case, so that a typo
      # fails as malformed rather than passing unread.
      STYLES = {
        '.md' => Style.new(marker: %r{\A {0,3}<!--\s*(?<close>/?)in-step:\s*(?<label>[a-z0-9-]+)\s*-->\s*\z},
                           candidate: %r{\A {0,3}<!--\s*/?\s*in[-_]?step\s*:}i),
        '.rb' => Style.new(marker: %r{\A\s*#\s*(?<close>/?)in-step:\s*(?<label>[a-z0-9-]+)\s*\z},
                           candidate: %r{\A\s*#\s*/?\s*in[-_]?step\s*:}i)
      }.freeze

      Parse = Struct.new(:blocks, :faults, keyword_init: true)

      def self.marked?(path)
        STYLES.key?(File.extname(path.to_s))
      end

      # The blocks of +text+, the content of +path+, and its first fault, if
      # any. Reading stops at a fault, since every marker after it is in doubt.
      def self.parse(path, text)
        new(path).parse(text)
      end

      def initialize(path)
        @path = path
        @style = STYLES.fetch(File.extname(path))
        @blocks = []
        @open_label = nil
        @open_line = nil
      end

      def parse(text)
        @text_lines = text.to_s.lines
        candidates(text).each do |line, number|
          fault = read_marker(line, number)
          return Parse.new(blocks: @blocks, faults: [fault]) if fault
        end
        fault = hidden_markers(text) || (fault(:unclosed, @open_line, @open_label) if @open_label)
        Parse.new(blocks: @blocks, faults: [fault].compact)
      end

      private

      def markdown?
        File.extname(@path) == '.md'
      end

      # A fence left open runs to the end of the file, so a stray opening
      # fence would hide every marker after it rather than fail.
      def hidden_markers(text)
        return unless markdown?

        opened = SkillSupport::Markdown.unclosed_fence(text)
        return unless opened

        hidden = text.to_s.each_line(chomp: true).drop(opened).any? { |line| @style.candidate.match?(line) }
        fault(:unclosed_fence, opened, nil) if hidden
      end

      # Each line that looks like a marker, with its number. A malformed one
      # is still a candidate, so that a typo fails rather than passing unread.
      def candidates(text)
        lines(text).each_with_index.filter_map do |(line, fenced), index|
          [line, index + 1] if !fenced && @style.candidate.match?(line)
        end
      end

      def lines(text)
        return SkillSupport::Markdown.lines_with_fences(text) if markdown?

        text.to_s.each_line(chomp: true).map { |line| [line, false] }
      end

      def read_marker(line, number)
        match = @style.marker.match(line)
        return fault(:malformed, number, nil) unless match

        match[:close].empty? ? open_block(match[:label], number) : close_block(match[:label], number)
      end

      def open_block(label, number)
        return fault(:nested, number, label) if @open_label

        @open_label = label
        @open_line = number
        nil
      end

      def close_block(label, number)
        return fault(:mismatched, number, label) unless label == @open_label

        @blocks << Block.new(label: label, path: @path, first_line: @open_line, last_line: number,
                             text: @text_lines[(@open_line - 1)...number].join)
        @open_label = nil
        nil
      end

      def fault(kind, line, label)
        open_label = kind == :unclosed ? nil : @open_label
        Fault.new(kind: kind, path: @path, line: line, label: label, open_label: open_label)
      end
    end
  end
end
