# frozen_string_literal: true

require_relative 'body_edit'
require_relative 'closing_lines'

module Do
  # Brings the closing lines (ClosingLines) of the pull request open on
  # /do's branch into line with what Closing says it closes now, through
  # BodyEdit's one-writer discipline, for the issue and its sub-issues here.
  # A line comes out only when its issue is held open for a reason of
  # substance; held only as unverified, it stays, since its presence shows
  # an earlier run's QA verified it, and a tick missed since mustn't strip
  # it. Into a base other than the default branch, where GitHub ignores
  # closing lines, it changes nothing.
  class PullRequestSync
    # Held for these alone, an issue keeps its line.
    UNVERIFIED = %i[unverified_boxes unverified_items].freeze

    # +removed+ and +kept+ are the Closing::Held whose lines came out or
    # stayed, +added+ the numbers given a line. +still_closing+ are the
    # Closing::Held that GitHub's closing list, as read before the write,
    # has the pull request close through something record doesn't write: a
    # sidebar link, "Fixes #N" and the like.
    Result = Struct.new(:number, :removed, :added, :kept, :written, :still_closing, keyword_init: true)

    # +issue+ is the RecordIssue and +closing+ its Closing.
    def initialize(issue, closing, dry_run:)
      @issue = issue
      @closing = closing
      @dry_run = dry_run
    end

    # +pull_request+ is OpenPullRequests' Entry.
    def call(pull_request, into_default:)
      return untouched(pull_request) unless into_default

      body = BodyEdit.pull_request(@issue.github, @issue.repository, pull_request.number)
      before = body.read
      lines = ClosingLines.new(before, managed_numbers)
      plan(pull_request, lines).tap { |result| write(body, before, lines, result) }
    end

    private

    # Marks +result+ written once it has written its changes.
    def write(body, before, lines, result)
      after = lines.edit(add: result.added, remove: result.removed.map { |held| held.record.number })
      return if @dry_run || after == before

      body.write(before, after)
      result.written = true
    end

    def untouched(pull_request)
      Result.new(number: pull_request.number, removed: [], added: [], kept: [], written: false, still_closing: [])
    end

    # What the sync changes, before it writes anything.
    def plan(pull_request, lines)
      numbers = lines.numbers
      removed, kept = held_with_lines(numbers).partition { |held| (held.reasons - UNVERIFIED).any? }
      Result.new(number: pull_request.number, removed: removed, added: @closing.closing - numbers, kept: kept,
                 written: false, still_closing: still_closing(pull_request, numbers))
    end

    def managed_numbers
      [@issue.issue.number, *@issue.view.query.sub_issues.select { |record| here?(record) }.map(&:number)]
    end

    def held_with_lines(numbers)
      @closing.held.select { |held| line?(held, numbers) }
    end

    # Those with a line are named as removed or kept instead.
    def still_closing(pull_request, numbers)
      @closing.held.select do |held|
        !line?(held, numbers) && pull_request.closing_references.any? { |reference| reference.names?(held.record) }
      end
    end

    def line?(held, numbers)
      here?(held.record) && numbers.include?(held.record.number)
    end

    def here?(record)
      @issue.view.here?(record)
    end
  end
end
