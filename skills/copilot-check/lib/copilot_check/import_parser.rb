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
    # PATH_MAX: Claude Code can open no longer path, and a cap keeps each
    # run's candidates, which grow with the square of its length, small.
    MAX_RUN_BYTES = 4096
    RUN = /\G@((?:[^#{WHITESPACE}\\]|\\ ){1,#{MAX_RUN_BYTES}})/
    ESCAPED_SPACE = '\\ '
    FRAGMENT = '#'
    COMMENT = /<!--.*?-->/m
    # Where a run may stop being a path though no punctuation says so.
    URL_STARTS = %w[http:// https:// ftp:// www.].freeze
    ALPHANUMERIC = /[[:alnum:]]/
    # A file whose runs give more candidates than this in one reading of
    # it, counted before duplicates go, as a line of @ does, would take too
    # long to follow.
    MAX_CANDIDATES = 10_000

    # Raised once a reading of a file has given MAX_CANDIDATES candidates
    # and gives another.
    class TooManyCandidates < StandardError; end

    module_function

    # Each path +text+ may import, once, in the order first found. Raises
    # TooManyCandidates.
    def imports(text)
      [text, text.gsub(COMMENT, '')].uniq.flat_map { |reading| read(reading) }.uniq
    end

    # The candidates of one reading of a file, with every duplicate.
    def read(text)
      found = []
      each_run(text) do |run|
        candidates(run) do |candidate|
          raise TooManyCandidates if found.length >= MAX_CANDIDATES

          found << candidate
        end
      end
      found
    end

    # Yields every run, one from each "@", runs inside one another
    # included, with "\ " made a space and cut at the first "#".
    def each_run(text)
      text.to_enum(:scan, /@/).map { Regexp.last_match.begin(0) }.each do |start|
        run = RUN.match(text, start)
        run &&= run[1].gsub(ESCAPED_SPACE, ' ').split(FRAGMENT, 2).first.byteslice(0, MAX_RUN_BYTES).scrub('')
        yield run unless run.nil? || run.empty?
      end
    end

    # +run+ whole and each start of it that ends before or at a character
    # that isn't a letter or digit, as an email autolink after one may end
    # Claude Code's path just past it (@a.md;user@host.com imports a.md;),
    # or before a URL inside it.
    def candidates(run)
      yield run
      ends(run).each { |index| yield run[0...index] }
    end

    # Where +run+'s shorter candidates end.
    def ends(run)
      cuts = run.each_char.with_index.filter_map { |character, index| index unless ALPHANUMERIC.match?(character) }
      [*cuts, *cuts.map(&:succ), *url_starts(run)].select { |index| index.positive? && index < run.length }.uniq.sort
    end

    def url_starts(run)
      URL_STARTS.flat_map { |start| run.to_enum(:scan, start).map { Regexp.last_match.begin(0) } }
    end

    private_class_method :read, :each_run, :candidates, :ends, :url_starts
  end
end
