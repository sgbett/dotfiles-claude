# frozen_string_literal: true

module CopilotCheck
  # How much the import walk may read and go through, each budget named for
  # the case a base that needs more is held as.
  class WalkBudget
    MAX_FILE_READS = 100
    # Links, as under a .claude directory that links each skill, can be
    # many more than the files that import, and cost a read each too.
    MAX_LINK_READS = 1000
    # Files, directories and links the walk goes through, each once for
    # each path and way it is reached by, so that links leading back into
    # what they are in end.
    MAX_VISITS = 10_000
    FILE_READS = 'too_many_reads'
    LINK_READS = 'too_many_link_reads'
    VISITS = 'too_many_visits'
    LIMITS = { FILE_READS => MAX_FILE_READS, LINK_READS => MAX_LINK_READS, VISITS => MAX_VISITS }.freeze

    # Raised once a budget is spent and more is needed; its message is the
    # budget's case.
    class Exhausted < StandardError; end

    def initialize
      @spent = Hash.new(0)
    end

    # Spends one of +budget+ (FILE_READS, LINK_READS or VISITS).
    def spend(budget)
      raise Exhausted, budget if @spent[budget] >= LIMITS.fetch(budget)

      @spent[budget] += 1
    end
  end
end
