# frozen_string_literal: true

require_relative 'checklist'
require_relative 'ci_signal'
require_relative 'closing'
require_relative 'copilot_signal'
require_relative 'open_pull_requests'
require_relative 'pull_request_sync'
require_relative 'reasons'
require_relative 'record_issue'

module Do
  # `record closes <issue> --base B [--branch NAME [--dry-run]]
  # [--verified-items IDS] [--verified-boxes POSITIONS --boxes-digest D]`:
  # the issues /do's PR closes under the Closing rule, as `Closes #N` lines
  # when B is this repository's default branch, where GitHub acts on them,
  # or else as the numbers the lead closes by hand; and every issue left
  # open, with why. One that may not be named on GitHub is listed only
  # under "session_only". The positions name boxes facts counted, whose
  # digest is D. When the body's boxes no longer have it, or a line of the
  # body or the ledger reads like a box Checklist can't place, nothing
  # closes, and the issue is held open for it rather than the run stopped.
  # The issue closes only once no sub-issue is still open, here or in
  # another repository, other than those the PR closes beside it; a
  # sub-issue here that waits to be built never closes. Both are read as
  # GitHub tells them now rather than as facts did.
  # Beside them it gives the Copilot signal for B (CopilotSignal), whether
  # B has CI (CiSignal), and whether /do opens its PR as a draft by default.
  # Without --branch it writes nothing, so takes no lock. With it, the PR
  # already open on NAME, if one is (OpenPullRequests), has its closing
  # lines brought into line (PullRequestSync), under the issue's lock unless
  # it is a dry run; an untrusted author's PR, more than one, or one into
  # another base stops it, writing nothing. Each held issue that PR still
  # closes through something record doesn't write is named under
  # "still_closing", or "session_only" where it may not be named.
  class Closes
    # +options+ are RecordArguments' Options.
    def initialize(options, runner:)
      @options = options
      @runner = runner
    end

    def call
      RecordIssue.locate(@options.reference, runner: @runner, writes: writes?) { |issue| decide(issue) }
    end

    private

    # QA's ids and positions are resolved only where the boxes they name can
    # be placed.
    def decide(issue)
      return Reasons.stop(Reasons::NO_LEDGER) unless issue.ledger

      boxes, unplaced = issue_boxes(issue)
      items, verified_boxes, missing = unplaced.empty? ? verified(issue.ledger, boxes) : [[], [], []]
      return Reasons.stop(Reasons::BOX_MISSING, missing: missing) unless missing.empty?

      report(issue, Closing.new(issue.view, boxes: boxes, verified_items: items, verified_boxes: verified_boxes,
                                            unplaced: unplaced))
    end

    # The issue body's boxes, nil where its criteria live in the ledger, and
    # why the boxes QA verified can't be placed, if they can't: the body's
    # boxes aren't the ones facts counted, or a line of the body or the
    # ledger reads like a box Checklist can't place.
    def issue_boxes(issue)
      _body, reading = issue.issue_reading if issue.criteria_in_body?
      ambiguous = reading&.ambiguous? || !issue.ledger.ambiguous.empty?
      [reading&.boxes, [(:boxes_changed if changed?(reading)), (:boxes_ambiguous if ambiguous)].compact]
    end

    # Whether the body's boxes are no longer the ones facts counted, where
    # the call gave their digest.
    def changed?(reading)
      !reading.nil? && !@options.boxes_digest.nil? && reading.digest != @options.boxes_digest
    end

    # The ledger items and the boxes QA verified, and the ids and positions
    # that name none. Positions name boxes only where the body holds the
    # criteria.
    def verified(ledger, boxes)
      items, missing_items = ledger.resolve(@options.verified_items || [])
      found, missing_boxes = boxes ? Checklist.at(boxes, @options.verified_boxes || []) : [[], []]
      [items, found, missing_items + missing_boxes]
    end

    def writes?
      !@options.branch.nil? && !@options.dry_run
    end

    def report(issue, closing)
      fields = closing_fields(issue.view.query.default_branch_ref, closing)
      return proceed(issue, closing, fields) unless @options.branch

      pull_requests = open_pull_requests(issue)
      refusal = pull_requests.refusal(@options.base)
      return Reasons.stop(refusal, pull_requests: pull_requests.to_a) if refusal

      proceed(issue, closing, fields, sync(issue, closing, pull_requests.only, fields))
    end

    def open_pull_requests(issue)
      OpenPullRequests.read(issue.github, issue.view, @options.branch)
    end

    # PullRequestSync's Result for +pull_request+, or nil for none open.
    def sync(issue, closing, pull_request, fields)
      return unless pull_request

      PullRequestSync.new(issue, closing, dry_run: @options.dry_run)
                     .call(pull_request, into_default: fields[:base_is_default])
    end

    def proceed(issue, closing, fields, sync = nil)
      view = issue.view
      held, hidden = nameable(view, closing.held)
      synced, hidden_synced = sync_fields(view, sync)
      SkillSupport::Outcome.proceed(**fields,
                                    criteria: closing.criteria, held: held, **synced,
                                    **review_fields(issue), session_only: { held: hidden, **hidden_synced })
    end

    # The fields --branch adds, and those it adds to session_only.
    def sync_fields(view, sync)
      return [{}, {}] unless @options.branch

      still_closing, hidden = nameable(view, sync&.still_closing || [])
      [{ pull_request: sync && pull_request(view, sync), still_closing: still_closing }, { still_closing: hidden }]
    end

    def pull_request(view, sync)
      { number: sync.number, removed: listed(view, sync.removed), added: sync.added.map { |number| "##{number}" },
        kept: listed(view, sync.kept), written: sync.written, dry_run: @options.dry_run }
    end

    # +held+ listed where GitHub text may name them, and apart where it may
    # not.
    def nameable(view, held)
      held.partition { |entry| view.nameable?(entry.record) }.map { |entries| listed(view, entries) }
    end

    # Read again, not taken from pre-flight, whose output compaction may
    # have dropped by the time the lead decides on a draft and the chain;
    # the instructions at B's tip, as closes has no base commit.
    def review_fields(issue)
      copilot = CopilotSignal.new(issue.github).read(issue.repository, branch: @options.base, ref: @options.base)
      ci = CiSignal.new(issue.github).read(issue.repository, base: @options.base)
      { copilot_review: copilot.to_h, ci: ci.to_h, draft_default: draft_default?(copilot, ci) }
    end

    # A draft only holds CI off while Copilot's review loop runs, so it is
    # the default only where there is both a loop and CI to hold off.
    def draft_default?(copilot_signal, ci_signal)
      copilot_signal.signal? && ci_signal.present
    end

    # GitHub acts on closing keywords only in a pull request into the
    # default branch.
    def closing_fields(default_branch, closing)
      base_is_default = @options.base == default_branch
      numbers = closing.closing
      { base: @options.base, default_branch: default_branch, base_is_default: base_is_default,
        closes_lines: base_is_default ? numbers.map { |number| "Closes ##{number}" } : [],
        close_by_hand: base_is_default ? [] : numbers }
    end

    def listed(view, held)
      held.map do |entry|
        { reference: view.reference(entry.record), reasons: entry.reasons, unverified: entry.unverified }.compact
      end
    end
  end
end
