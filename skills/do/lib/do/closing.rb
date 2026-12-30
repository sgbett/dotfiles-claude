# frozen_string_literal: true

module Do
  # The owner's closing rule (sgbett/dotfiles-claude#24), which replaced two
  # that disagreed: the issue closes only when QA has verified every
  # acceptance box, and no sub-issue is still open, here or in another
  # repository. A closed one whose author isn't trusted counts as open: one
  # elsewhere always, one here (IssueView#settled?) until QA has verified its
  # ledger box (sgbett/dotfiles-claude#66). Each of this repository's
  # sub-issues in the ledger closes once its box is verified, beside the
  # issue. A box already ticked was verified by an earlier run. A sub-issue
  # here that waits to be built (IssueView#waiting) never closes, whatever
  # its box says (sgbett/dotfiles-claude#46).
  class Closing
    # An issue the PR doesn't close: the issue itself, or a sub-issue, here
    # or elsewhere, that holds it open. +unverified+, for the issue, lists
    # the boxes (positions) or ledger items (ids) QA has yet to verify.
    Held = Struct.new(:record, :reasons, :unverified, keyword_init: true)

    # +view+ is the issue's IssueView, which has a ledger. +boxes+ are the
    # Checklist boxes of the issue body, nil when its criteria live in the
    # ledger. +verified_items+ are the ledger Items, and +verified_boxes+
    # the issue body's Boxes, QA verified. +unplaced+ are the reasons
    # (Reasons::HELD) the boxes QA verified can't be placed, if they can't:
    # then no box counts as verified or not, nothing closes, and the issue
    # and this repository's unsettled sub-issues are held for them.
    def initialize(view, boxes:, verified_items:, verified_boxes:, unplaced:)
      @view = view
      @boxes = boxes
      @item_positions = verified_items.map(&:position)
      @box_positions = verified_boxes.map(&:position)
      @unplaced = unplaced
    end

    # :issue_boxes, or :ledger_items when the body holds no boxes, or isn't
    # where the criteria live.
    def criteria
      @boxes.nil? || @boxes.empty? ? :ledger_items : :issue_boxes
    end

    # The numbers of the issues to close, the issue's last: closed by hand
    # in this order, a run cut short never leaves it closed before a
    # sub-issue.
    def closing
      return [] unless @unplaced.empty?

      issue_number = issue.number if issue_reasons.empty?
      [*verified_sub_issues, issue_number].compact.uniq
    end

    def held
      unless issue_reasons.empty?
        issue_held = Held.new(record: issue, reasons: issue_reasons, unverified: (unverified unless unverified.empty?))
      end
      [issue_held, *sub_issues_held, *elsewhere_held].compact
    end

    private

    def issue
      @view.query.issue
    end

    def issue_reasons
      @issue_reasons ||= [*@unplaced, criteria_reason, *unsettled_reasons, *elsewhere_reasons(elsewhere)].compact
    end

    # For a sub-issue here whether it waits or not, and has a box or not.
    def unsettled_reasons
      [(:sub_issue_open if left_unsettled.any?(&:open?)),
       (:sub_issue_closed_author_untrusted unless left_unsettled.all?(&:open?))]
    end

    def criteria_reason
      return if unverified.empty?

      criteria == :issue_boxes ? :unverified_boxes : :unverified_items
    end

    # Why +records+, sub-issues in other repositories, hold an issue open.
    def elsewhere_reasons(records)
      [(:open_elsewhere if records.any?(&:open?)),
       (:untrusted_elsewhere unless records.all? { |record| trusted?(record) })].compact
    end

    def unverified
      return [] unless @unplaced.empty?

      @unverified ||= criteria == :issue_boxes ? unverified_boxes : unverified_items
    end

    def unverified_boxes
      @boxes.reject { |box| box.checked || @box_positions.include?(box.position) }.map(&:position)
    end

    # A sub-issue elsewhere is never built here; the rule for those settles
    # it instead. A settled one here needs no tick, as when it was left
    # waiting and delivered by its own run.
    def unverified_items
      @view.ledger.items.reject { |item| settled?(item) || verified?(item) }.map(&:id)
    end

    def settled?(item)
      item.kind == :sub_issue_elsewhere || (item.kind == :sub_issue && @view.settled?(item.sub_issue))
    end

    def verified?(item)
      item.checked || @item_positions.include?(item.position)
    end

    def sub_issue_items
      @view.ledger.items.select { |item| item.kind == :sub_issue }
    end

    def verified_sub_issues
      @verified_sub_issues ||= sub_issue_items.filter_map { |item| item.sub_issue.number if closes?(item) }
    end

    # A sub-issue with an open sub-issue of its own is a parent held open,
    # as the issue is.
    def closes?(item)
      verified?(item) && !@view.waiting?(item.sub_issue) && !@view.open_sub_issues?(item.sub_issue)
    end

    def sub_issues_held
      left_unsettled.map { |sub_issue| Held.new(record: sub_issue, reasons: sub_issue_reasons(sub_issue)) }
    end

    # This repository's unsettled sub-issues the PR doesn't close, as QA
    # hasn't verified them or they wait, in the ledger or not: every one, when
    # its boxes can't be placed.
    def left_unsettled
      return unsettled_here unless @unplaced.empty?

      @left_unsettled ||= unsettled_here.reject { |sub_issue| verified_sub_issues.include?(sub_issue.number) }
    end

    # Why a sub-issue waits, or is a parent held open, stands in for its
    # ledger box's reason or, for a closed one, its author's.
    def sub_issue_reasons(sub_issue)
      own = [*@view.waiting(sub_issue), (:sub_issue_open if @view.open_sub_issues?(sub_issue))].compact
      return [*@unplaced, *own] unless @unplaced.empty?
      return own unless own.empty?
      return [:sub_issue_closed_author_untrusted] unless sub_issue.open?

      [in_ledger?(sub_issue) ? :unverified_items : :not_in_ledger]
    end

    def unsettled_here
      @view.query.sub_issues.select { |sub_issue| @view.here?(sub_issue) && !@view.settled?(sub_issue) }
    end

    def in_ledger?(sub_issue)
      sub_issue_items.any? { |item| item.sub_issue.number == sub_issue.number }
    end

    def elsewhere
      @view.query.sub_issues.reject { |sub_issue| @view.here?(sub_issue) }
    end

    def elsewhere_held
      elsewhere.filter_map do |sub_issue|
        reasons = elsewhere_reasons([sub_issue])
        Held.new(record: sub_issue, reasons: reasons) unless reasons.empty?
      end
    end

    def trusted?(record)
      @view.trust.issue(record).trusted
    end
  end
end
