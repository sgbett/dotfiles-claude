# frozen_string_literal: true

require_relative 'body_edit'
require_relative 'closing_keywords'
require_relative 'closing_lines'

module Do
  # The open pull request's body has a carriage return GitHub reads as a
  # line break, on +lines+ (counting from 1). Not a tool failure: record
  # stops with Reasons::BARE_CARRIAGE_RETURN.
  class BareCarriageReturn < StandardError
    attr_reader :pull_request, :lines

    def initialize(pull_request, lines)
      @pull_request = pull_request
      @lines = lines
      super("carriage return on lines #{lines.join(', ')}")
    end
  end

  # The open pull request's body, once edited, wouldn't read as having
  # exactly the closing lines intended. Not a tool failure: record stops
  # with Reasons::CLOSING_LINES_HIDDEN.
  class ClosingLinesHidden < StandardError
    attr_reader :pull_request

    def initialize(pull_request)
      @pull_request = pull_request
      super('the edited closing lines would not read as intended')
    end
  end

  # Brings the closing lines (ClosingLines) of the pull request open on
  # /do's branch into line with what Closing says it closes now, through
  # BodyEdit's one-writer discipline, for the issue and its sub-issues here.
  # A line comes out whenever its issue is held open, for any reason: held
  # only as unverified, it may be for a box the owner added after the line
  # was written, and a PR that closed the issue on merge would break the
  # closing rule. A run cut short before its ticks loses a line, and says
  # so, for the user to tick what QA verified and run again; an early close
  # can't be undone. Into a base other than the default branch, where GitHub
  # ignores closing lines, it changes nothing.
  class PullRequestSync
    # +removed+ are the Closing::Held whose lines came out, +added+ the
    # numbers given a line. +still_closing+ are the Closing::Held the pull
    # request still closes through something record doesn't write: a
    # sidebar link, "Fixes #N" and the like. For one whose line comes out,
    # that is a link by hand, or a closing keyword in the body as written
    # (ClosingKeywords), since GitHub's full list, read before the write,
    # still counts the line; for any other, GitHub's full list.
    Result = Struct.new(:number, :removed, :added, :written, :still_closing, keyword_init: true)

    # +issue+ is the RecordIssue and +closing+ its Closing.
    def initialize(issue, closing, dry_run:)
      @issue = issue
      @closing = closing
      @dry_run = dry_run
    end

    # +pull_request+ is OpenPullRequests' Entry. Raises BareCarriageReturn
    # or ClosingLinesHidden, writing nothing, when the body's lines can't be
    # read, or wouldn't come out, as intended.
    def call(pull_request, into_default:)
      return untouched(pull_request) unless into_default

      body = BodyEdit.pull_request(@issue.github, @issue.repository, pull_request.number)
      before = body.read
      lines = readable_lines(pull_request, before)
      result = plan(pull_request, lines)
      after = edited(lines, result)
      result.still_closing = still_closing(pull_request, lines.numbers, after)
      result.tap { write(body, before, after, result) }
    end

    private

    def readable_lines(pull_request, before)
      lines = ClosingLines.new(before, managed_numbers)
      raise BareCarriageReturn.new(pull_request.number, lines.carriage_returns) unless lines.carriage_returns.empty?

      lines
    end

    # The body with +result+'s changes made, checked on a dry run just the
    # same.
    def edited(lines, result)
      change = { add: result.added, remove: result.removed.map { |held| held.record.number } }
      after = lines.edit(**change)
      raise ClosingLinesHidden, result.number unless lines.edited?(after, **change)

      after
    end

    # Marks +result+ written once it has written +after+.
    def write(body, before, after, result)
      return if @dry_run || after == before

      body.write(before, after)
      result.written = true
    end

    def untouched(pull_request)
      Result.new(number: pull_request.number, removed: [], added: [], written: false, still_closing: [])
    end

    # What the sync changes, before it writes anything.
    def plan(pull_request, lines)
      numbers = lines.numbers
      Result.new(number: pull_request.number, removed: held_with_lines(numbers), added: @closing.closing - numbers,
                 written: false)
    end

    def managed_numbers
      [@issue.issue.number, *@issue.view.query.sub_issues.select { |record| here?(record) }.map(&:number)]
    end

    def held_with_lines(numbers)
      @closing.held.select { |held| line?(held, numbers) }
    end

    def still_closing(pull_request, numbers, after)
      @closing.held.select do |held|
        if line?(held, numbers)
          listed?(pull_request.linked_references, held) || keyword?(after, held)
        else
          listed?(pull_request.closing_references, held)
        end
      end
    end

    def listed?(references, held)
      references.any? { |reference| reference.names?(held.record) }
    end

    def keyword?(body, held)
      ClosingKeywords.reference?(body, held.record, home: @issue.view.query.repository, host: @issue.github.host)
    end

    def line?(held, numbers)
      here?(held.record) && numbers.include?(held.record.number)
    end

    def here?(record)
      @issue.view.here?(record)
    end
  end
end
