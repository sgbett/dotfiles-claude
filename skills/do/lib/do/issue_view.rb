# frozen_string_literal: true

require_relative 'ledger'
require_relative 'trust'
require_relative 'visibility'

module Do
  # One issue's facts as /do's rules read them, for every script: who is
  # trusted, what GitHub text may name, which comment is the ledger,
  # whether the issue or one above it is a discovery, whether it waits on
  # another, and which of its sub-issues are settled or wait to be built.
  class IssueView
    # GitHub compares label names ignoring case.
    DISCOVERY_LABEL = 'discovery'

    attr_reader :query, :trust, :ledger, :ignored_markers

    # +query+ is IssueQuery's Result for an issue.
    def initialize(query)
      @query = query
      @trust = Trust.new(viewer: query.viewer, home: query.repository)
      @ledger, @ignored_markers = locate_ledger
    end

    # The issue's parent, one above it, a sub-issue or a blocker: may GitHub
    # text name it?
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
      discovery_label?(query.issue.labels)
    end

    # The parent alone, as facts reports it beside the parent's other fields;
    # what stops a run is discovery_above.
    def parent_discovery?
      !query.parent.nil? && discovery_label?(query.parent.labels)
    end

    # The nearest issue above this one labelled discovery, its parent's
    # record or an Ancestor, whatever its state; nil for none. What the issue
    # is part of is then still open, though a sub-issue made before the
    # question was reopened carries no label of its own.
    def discovery_above
      [query.parent, *query.ancestors].compact.find { |record| discovery_label?(record.labels) }
    end

    # Whether the issue has an open "blocked by" link. A closed one never
    # counts.
    def blocked?
      query.open_blockers.positive?
    end

    # Whether +record+, a sub-issue in this repository, needs nothing more: it
    # is closed and its author trusted. Anyone can close an issue they wrote,
    # so a stranger's closing says nothing of the work (#66).
    def settled?(record)
      !record.open? && trust.issue(record).trusted
    end

    # Why +record+, a sub-issue, waits to be built: :waiting_discovery when
    # it is labelled discovery, :waiting_blocked while it has an open
    # "blocked by" link. Only one here that isn't settled waits, as one
    # elsewhere is never built here.
    def waiting(record)
      raise ArgumentError, "not a sub-issue's record" if record.open_blockers.nil?
      return [] if !here?(record) || settled?(record)

      [(:waiting_discovery if discovery_label?(record.labels)),
       (:waiting_blocked if record.open_blockers.positive?)].compact
    end

    def waiting?(record)
      !waiting(record).empty?
    end

    # Whether +record+, a sub-issue, has an open sub-issue of its own, so is
    # itself a parent the PR mustn't close.
    def open_sub_issues?(record)
      raise ArgumentError, "not a sub-issue's record" if record.open_sub_issues.nil?

      record.open_sub_issues.positive?
    end

    # The ledger's first item this run builds, past any sub-issue that
    # waits; nil without a ledger.
    def first_unbuilt
      waiting = query.sub_issues.select { |sub_issue| waiting?(sub_issue) }.map(&:number)
      ledger&.first_unbuilt(except: waiting)
    end

    # :issue and :parent when their authors aren't trusted.
    def untrusted_authors
      untrusted = []
      untrusted << :issue unless trust.here(query.issue.author).trusted
      untrusted << :parent if query.parent && !trust.issue(query.parent).trusted
      untrusted
    end

    private

    def discovery_label?(names)
      names.any? { |name| name.casecmp?(DISCOVERY_LABEL) }
    end

    def locate_ledger
      comment, ignored = Ledger.locate(query.comments) { |marker| trust.here(marker.author).trusted }
      [comment && Ledger.new(comment, sub_issues: query.sub_issues, home: query.repository), ignored]
    end
  end
end
