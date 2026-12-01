# frozen_string_literal: true

module CopilotCheck
  # The @path imports in an instruction file's text, as Claude Code finds
  # them (code.claude.com/docs/en/memory.md): "@" at a line's start or after
  # whitespace, then the path up to the next whitespace, "\ " standing for a
  # space. It skips only what the docs say Claude Code skips, fenced code
  # blocks and code spans, and only where the skip is certain: any gap
  # between this and Claude Code's own parser is a way round the gate, so
  # where the two could differ it errs towards finding an import. HTML
  # comments and quoted paths still count.
  module ImportParser
    # JavaScript's \s, which Claude Code's own pattern matches whitespace
    # with: Unicode's spaces, the BOM among them.
    WHITESPACE = "\t\n\v\f\r    -     　﻿"
    # Claude Code may match each run of text between inline elements on its
    # own, so "@" straight after the end of one, as in **bold**@path, may
    # start an import too.
    INLINE_ENDS = '`*_~)>\]'
    IMPORT = /(?:\A|(?<=[#{WHITESPACE}#{INLINE_ENDS}]))@((?:[^#{WHITESPACE}\\]|\\ )+)/
    ESCAPED_SPACE = '\\ '
    BLANK = /\A[ \t]*\z/
    OPENING_FENCE = SkillSupport::Markdown::OPENING_FENCE
    # CommonMark's HTML blocks, by how each starts, what ends it, and how
    # many lines before the line that ends it it ends: the line itself, or
    # the one before a blank line. A fence inside one is no fence, and a
    # code span may not be one either, as a tag's attribute can hold a
    # backtick.
    HTML_BLOCKS = [
      [/\A {0,3}<(?:script|pre|style|textarea)(?:[ \t>]|\z)/i, %r{</(?:script|pre|style|textarea)>}i, 0],
      [/\A {0,3}<!--/, /-->/, 0],
      [/\A {0,3}<\?/, /\?>/, 0],
      [/\A {0,3}<!\[CDATA\[/, /\]\]>/, 0],
      [/\A {0,3}<![A-Za-z]/, />/, 0],
      [/\A {0,3}</, BLANK, 1]
    ].freeze
    BACKTICKS = /`+/
    # A backslash before a backtick may escape it, and a "<" before one may
    # open a tag holding it, so either makes where a span starts and ends
    # uncertain.
    UNCERTAIN_SPANS = /\\`|<[^>]*`/
    # A table splits a row at "|" before it reads the cells' code spans.
    TABLE_CELL = '|'

    # A run of lines with no blank line, fence or HTML block's end inside
    # it; +html+ whether it is an HTML block.
    Paragraph = Struct.new(:lines, :html)

    module_function

    # Each import's path in +text+, as written, with "\ " made a space; a
    # path once for each time it is imported.
    def imports(text)
      paragraphs(text.each_line(chomp: true).to_a).flat_map do |paragraph|
        lines = paragraph.lines
        lines = lines.map { |line| without_code_spans(line) } if spans_certain?(paragraph)
        lines.flat_map { |line| line.scan(IMPORT).flatten.map { |path| path.gsub(ESCAPED_SPACE, ' ') } }
      end
    end

    # The lines outside fenced code blocks, as Paragraphs. A fence left open
    # isn't skipped: CommonMark runs it to the end, but an opening fence
    # that nothing closes may be text that only looks like one.
    def paragraphs(lines)
      paragraphs = [Paragraph.new([], false)]
      index = 0
      index = take(lines, index, paragraphs) + 1 while index < lines.length
      paragraphs
    end

    # Puts the line at +index+, with the block it starts, into +paragraphs+,
    # giving the index of the last line taken.
    def take(lines, index, paragraphs)
      if (ending = html_block_end(lines, index))
        paragraphs.push(Paragraph.new(lines[index..ending], true), Paragraph.new([], false))
      elsif (ending = closing_fence(lines, index)) || BLANK.match?(lines[index])
        paragraphs << Paragraph.new([], false)
      else
        paragraphs.last.lines << lines[index]
      end
      ending || index
    end

    # The index of the last line of an HTML block starting at +index+, or
    # nil when none starts there. One whose end never comes runs to the end.
    def html_block_end(lines, index)
      line = lines[index]
      start, ending, before = HTML_BLOCKS.find { |opening, _| opening.match?(line) }
      return unless start
      return index if before.zero? && ending.match?(line.sub(start, ''))

      later = ((index + 1)...lines.length).find { |each| ending.match?(lines[each]) }
      later ? later - before : lines.length - 1
    end

    # The index of the line that closes a fence opened at +index+, or nil
    # when the line opens none or nothing closes it.
    def closing_fence(lines, index)
      fence = lines[index][OPENING_FENCE, 'fence']
      return unless fence

      closing = /\A {0,3}#{Regexp.escape(fence[0])}{#{fence.length},}[ \t]*\z/
      ((index + 1)...lines.length).find { |later| closing.match?(lines[later]) }
    end

    # Whether every code span in +paragraph+ is certain: each line's runs of
    # backticks pair up within the line, read left to right as CommonMark
    # pairs them, so that no span can reach from one line into another, and
    # nothing else on the lines can move where one starts or ends.
    def spans_certain?(paragraph)
      !paragraph.html && paragraph.lines.none? { |line| UNCERTAIN_SPANS.match?(line) } &&
        paragraph.lines.all? { |line| code_spans(line) }
    end

    # +line+ with each code span, backticks included, made spaces, bar one
    # holding "|", which a table may split.
    def without_code_spans(line)
      code_spans(line).each_with_object(line.dup) do |span, blanked|
        blanked[span] = ' ' * span.size unless line[span].include?(TABLE_CELL)
      end
    end

    # The ranges of +line+'s code spans, or nil when a run of backticks has
    # no run of the same length after it to close it.
    def code_spans(line)
      runs = backtick_runs(line)
      spans = []
      until runs.empty?
        opening = runs.shift
        closing = runs.index { |run| run.last == opening.last }
        return unless closing

        spans << (opening.first...runs[closing].sum)
        runs = runs.drop(closing + 1)
      end
      spans
    end

    # Each run of backticks in +line+, by its offset and length.
    def backtick_runs(line)
      line.to_enum(:scan, BACKTICKS).map { [Regexp.last_match.begin(0), Regexp.last_match[0].length] }
    end

    private_class_method :paragraphs, :take, :html_block_end, :closing_fence, :spans_certain?, :without_code_spans,
                         :code_spans, :backtick_runs
  end
end
