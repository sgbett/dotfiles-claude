# frozen_string_literal: true

module Do
  # The nearest issue above this one labelled discovery in `preflight facts`
  # output, by reference alone, or nil for none. One in a repository that may
  # not be named goes only in session_only.
  class DiscoveryReport
    def initialize(assessment)
      @assessment = assessment
      @discovery = assessment.discovery_above
    end

    def reference
      name if nameable?
    end

    def session_only
      name unless nameable?
    end

    private

    def name
      @discovery && @assessment.reference(@discovery)
    end

    def nameable?
      @discovery && @assessment.nameable?(@discovery)
    end
  end
end
