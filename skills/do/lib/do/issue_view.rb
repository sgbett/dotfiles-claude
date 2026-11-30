# frozen_string_literal: true

require_relative 'ledger'
require_relative 'trust'
require_relative 'visibility'

module Do
  # One issue's facts as /do's rules read them, for every script: who is
  # trusted, what GitHub text may name, which comment is the ledger,
  # whether the issue is a discovery and whether it waits on another.
  class IssueView
    OPEN = 'OPEN'
    # GitHub compares label names ignoring case.
    DISCOVERY_LABEL = 'discovery'

    attr_reader :query, :trust, :ledger, :ignored_markers

    # +query+ is IssueQuery's Result for an issue.
    def initialize(query)
      @query = query
      @trust = Trust.new(viewer: query.viewer, home: query.repository)
      @ledger, @ignored_markers = locate_ledger
    end

    # The issue's parent, a sub-issue or a blocker: may GitHub text name it?
    def nameable?(record)
      Visibility.nameable?(record.repository, query.repository)
    end

    def here?(record)
      record.repository.same_as?(query.repository)
    end

    # "#M" for an issue here, "owner/repo#M" for one elsewhere.
    def reference(record)
      here?(record) ? "##{record.number}" : "#{record.repository.name_with_owner}##{record.number}"
    end

    # Whether what to do is still open: the issue is labelled discovery.
    def discovery?
      query.issue_labels.any? { |name| name.casecmp?(DISCOVERY_LABEL) }
    end

    # Whether the issue has an open "blocked by" link: GitHub's count of open
    # blockers, backed by any open one it lists. A closed one never counts.
    def blocked?
      query.open_blockers.positive? || query.blockers.any? { |blocker| blocker.state == OPEN }
    end

    # :issue and :parent when their authors aren't trusted.
    def untrusted_authors
      untrusted = []
      untrusted << :issue unless trust.here(query.issue.author).trusted
      untrusted << :parent if query.parent && !trust.issue(query.parent).trusted
      untrusted
    end

    private

    def locate_ledger
      comment, ignored = Ledger.locate(query.comments) { |marker| trust.here(marker.author).trusted }
      [comment && Ledger.new(comment, sub_issues: query.sub_issues, home: query.repository), ignored]
    end
  end
end
