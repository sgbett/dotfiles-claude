# frozen_string_literal: true

module CopilotCheck
  # Every path an instruction file's text may import, as a superset of
  # those Claude Code finds (code.claude.com/docs/en/memory.md). Claude
  # Code runs its pattern over the text Markdown leaves between inline
  # elements, so where an import ends, and whether a code span or fence
  # hides it, turns on Markdown that no parser here can match exactly; any
  # gap between the two is a way round the gate. So nothing is skipped:
  # each "@" starts a run to the next whitespace, "\ " standing for a
  # space, cut at a "#"; and each run gives every path it could be, whole
  # and up to each point where Markdown or a URL could end it. The text is
  # read as written and with its HTML comments taken out, as Claude Code
  # reads an HTML block's text once its comments are. A candidate that
  # names nothing in the base is still protected, so this errs only
  # towards holding.
  module ImportParser
    # The whitespace both JavaScript's \s, which Claude Code's pattern uses,
    # and Unicode count, so a run ends where Claude Code's surely does; a
    # character only one of them counts ends a candidate as any other
    # character that isn't a letter or digit does.
    WHITESPACE = "\t\n\v\f\r \u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000"
    RUN = /\G@((?:[^#{WHITESPACE}\\]|\\ )+)/
    ESCAPED_SPACE = '\\ '
    FRAGMENT = '#'
    COMMENT = /<!--.*?-->/m
    # Where a run may stop being a path though no punctuation says so.
    URL_STARTS = %w[http:// https:// ftp:// www.].freeze
    ALPHANUMERIC = /[[:alnum:]]/

    module_function

    # Each path +text+ may import, once, in the order first found.
    def imports(text)
      [text, text.gsub(COMMENT, '')].uniq.flat_map { |each| runs(each) }.flat_map { |run| candidates(run) }.uniq
    end

    # Every run, one from each "@", runs inside one another included, with
    # "\ " made a space and cut at the first "#".
    def runs(text)
      text.to_enum(:scan, /@/).filter_map do
        run = RUN.match(text, Regexp.last_match.begin(0))
        run[1].gsub(ESCAPED_SPACE, ' ').split(FRAGMENT, 2).first if run
      end.reject(&:empty?)
    end

    # +run+ whole and each start of it that ends before a character that
    # isn't a letter or digit, or before a URL inside it.
    def candidates(run)
      ends = run.each_char.with_index.filter_map { |character, index| index unless ALPHANUMERIC.match?(character) }
      ends += URL_STARTS.flat_map { |start| run.to_enum(:scan, start).map { Regexp.last_match.begin(0) } }
      [run, *ends.select(&:positive?).sort.map { |index| run[0...index] }].uniq
    end

    private_class_method :runs, :candidates
  end
end
