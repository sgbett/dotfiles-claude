# frozen_string_literal: true

module Do
  # The issue's blockers in `preflight facts` output: GitHub's count of the
  # open ones, and each it lists by reference and state, with no title. One
  # in a repository that may not be named goes only in session_only.
  class BlockersReport
    def initialize(assessment)
      @assessment = assessment
      @nameable, @not_nameable = assessment.query.blockers.partition { |blocker| assessment.nameable?(blocker) }
    end

    def fields
      { open: @assessment.query.open_blockers, issues: @nameable.map { |blocker| blocker(blocker) } }
    end

    def session_only
      @not_nameable.map { |blocker| blocker(blocker) }
    end

    private

    def blocker(blocker)
      { reference: @assessment.reference(blocker), state: blocker.state }
    end
  end
end
