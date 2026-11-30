# frozen_string_literal: true

module Do
  # `preflight facts`' summary, the facts the lead's one-line summary needs
  # as short strings: the issue, any untrusted author (the issue's or its
  # parent's), the parent, the resume point, open gate findings, lines that
  # read like boxes /do can't place, ignored marker comments and skipped
  # sub-issues with their authors, and the sub-issues waiting to be built
  # with why. It names no repository that may not be named on GitHub.
  class Summary
    DELETED_ACCOUNT = 'a deleted account'
    NOT_NAMEABLE = "an issue in a repository that isn't public"
    AMBIGUOUS_BOXES = '%<body>s, lines %<lines>s: boxes /do cannot place, which hold the issue open in record ' \
                      'closes and stop record tick'

    def initialize(assessment)
      @assessment = assessment
      @query = assessment.query
    end

    def fields
      { issue: "#{@query.repository.name_with_owner}##{@query.issue.number}",
        untrusted_authors: untrusted_authors, parent: @query.parent && named(@query.parent),
        resume_point: resume_point, open_gate_findings: @assessment.gate.open,
        ambiguous_boxes: ambiguous_boxes, ignored_markers: ignored_markers, skipped_sub_issues: skipped_sub_issues,
        waiting_sub_issues: waiting_sub_issues }
    end

    private

    def resume_point
      @assessment.ledger&.first_unbuilt&.id
    end

    def ambiguous_boxes
      { 'issue body' => @assessment.issue_boxes&.ambiguous, 'ledger' => @assessment.ledger&.ambiguous }
        .reject { |_body, lines| lines.to_a.empty? }
        .map { |body, lines| format(AMBIGUOUS_BOXES, lines: lines.join(', '), body: body) }
    end

    def untrusted_authors
      @assessment.untrusted_authors.map do |who|
        "#{who} by #{login((who == :issue ? @query.issue : @query.parent).author)}"
      end
    end

    def ignored_markers
      @assessment.ignored_markers.map { |comment| "#{login(comment.author)} (comment #{comment.database_id})" }
    end

    # Resuming (references/resume.md) seeds a ledger only from trusted
    # sub-issues it may name.
    def skipped_sub_issues
      @query.sub_issues.reject { |sub_issue| @assessment.seedable?(sub_issue) }.map do |sub_issue|
        next NOT_NAMEABLE unless @assessment.nameable?(sub_issue)

        "#{named(sub_issue)} by #{login(sub_issue.author)} (#{@assessment.trust.issue(sub_issue).reason})"
      end
    end

    # Apart from skipped_sub_issues, which is about trust and seeding: a
    # waiting sub-issue is left unbuilt, whoever wrote it.
    def waiting_sub_issues
      @query.sub_issues.filter_map do |sub_issue|
        reasons = @assessment.waiting(sub_issue)
        "#{named(sub_issue)} (#{reasons.join(', ')})" unless reasons.empty?
      end
    end

    def named(record)
      @assessment.nameable?(record) ? @assessment.reference(record) : NOT_NAMEABLE
    end

    def login(author)
      author.login || DELETED_ACCOUNT
    end
  end
end
