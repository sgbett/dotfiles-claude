# frozen_string_literal: true

require_relative 'checklist'
require_relative 'reasons'
require_relative 'record_issue'

module Do
  # `record tick <issue> (--ledger IDS | --issue-boxes POSITIONS
  # --boxes-digest D) [--dry-run]`: ticks the boxes QA verified, in the
  # ledger comment or, when its author is trusted, the issue body, whose
  # boxes must still be the ones facts counted, with digest D. Each box
  # named must be exactly one of the body's boxes as Checklist reads them,
  # and the body must hold no line that reads like a box Checklist can't
  # place, or nothing is written. Only "[ ]" becomes "[x]", through
  # BodyEdit's one-writer discipline; nothing is written when no box is left
  # to tick, and a dry run takes no lock. The output names boxes by id or
  # position, never quoting the body. A ledger box whose sub-issue waits to
  # be built (IssueView#waiting) is never ticked but listed under "waiting"
  # with why, as is one already ticked, which stays so. The others are still
  # ticked: /do ticks once its PR is open, when a stop would strand the
  # records that follow (#66).
  class Tick
    # +options+ are RecordArguments' Options.
    def initialize(options, runner:)
      @options = options
      @runner = runner
    end

    def call
      RecordIssue.locate(@options.reference, runner: @runner, writes: !@options.dry_run) do |issue|
        @options.ledger ? tick_ledger(issue) : tick_issue_body(issue)
      end
    end

    private

    def tick_ledger(issue)
      return Reasons.stop(Reasons::NO_LEDGER) unless issue.ledger

      items, missing = issue.ledger.resolve(@options.ledger)
      return Reasons.stop(Reasons::BOX_MISSING, missing: missing) unless missing.empty?

      tick_ready(issue, @options.ledger.zip(items))
    end

    # Ticks the Items in +named+, each beside its id, but those whose
    # sub-issue waits.
    def tick_ready(issue, named)
      waiting, ready = named.partition { |_id, item| item.sub_issue && issue.view.waiting?(item.sub_issue) }
      refused = waiting.map { |_id, item| refusal(issue.view, item) }
      tick(issue.ledger_body, issue.ledger.comment.body, ready, target: :ledger, waiting: refused)
    end

    # The reference may always go on GitHub, as only a sub-issue in this
    # repository waits. A box already ticked would count as verified once the
    # wait ends, so the user has to hear of it.
    def refusal(view, item)
      { reference: view.reference(item.sub_issue), reasons: view.waiting(item.sub_issue), ticked: item.checked }
    end

    def tick_issue_body(issue)
      return Reasons.stop(Reasons::UNTRUSTED_ISSUE_AUTHOR) unless issue.issue_author_trusted?

      before, all = issue.issue_boxes(@options.boxes_digest)
      boxes, missing = Checklist.at(all, @options.issue_boxes)
      return Reasons.stop(Reasons::BOX_MISSING, missing: missing) unless missing.empty?

      tick(issue.issue_body, before, @options.issue_boxes.zip(boxes), target: :issue_body)
    end

    # +named+ pairs each id or position the call gave with its box, a ledger
    # Item or a Checklist Box; +fields+ go in the output as they are.
    def tick(body, before, named, target:, **fields)
      ticked, unticked = named.partition { |_name, box| box.checked }
      body.write(before, Checklist.tick(before, unticked.map(&:last))) unless @options.dry_run || unticked.empty?
      SkillSupport::Outcome.proceed(target: target, flipped: unticked.map(&:first), already: ticked.map(&:first),
                                    **fields, dry_run: @options.dry_run)
    end
  end
end
