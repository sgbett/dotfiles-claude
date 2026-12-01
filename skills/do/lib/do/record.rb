# frozen_string_literal: true

require_relative 'closes'
require_relative 'gate_record'
require_relative 'record_arguments'
require_relative 'scripts_checkout'
require_relative 'sub_issue_record'
require_relative 'tick'

module Do
  # skills/do/bin/record: /do's closing and recording. `closes` works out
  # what /do's PR closes and, given the branch, brings the closing lines of
  # the PR already open on it into line, the only body it writes; `tick`,
  # `gate` and `sub-issue` each edit one record in place: the ledger
  # comment, the issue body or the local gate file. Like `preflight check`,
  # each first asks about scripts that may not be the reviewed ones.
  module Record
    COMMANDS = { 'closes' => Closes, 'tick' => Tick, 'gate add' => GateRecord::Add, 'gate answer' => GateRecord::Answer,
                 'gate publish' => GateRecord::Publish, 'gate mark' => GateRecord::Mark,
                 'sub-issue' => SubIssueRecord }.freeze

    module_function

    # +skill_directory+ is where the running scripts live.
    def call(arguments, runner: SkillSupport::CommandRunner.new, skill_directory: ScriptsCheckout::SKILL_DIRECTORY)
      options = RecordArguments.parse(arguments, runner: runner)
      scripts = ScriptsCheckout.new(runner, skill_directory: skill_directory).examine(accepted: options.accept_scripts)
      return unreviewed(scripts) if scripts.ask

      COMMANDS.fetch(options.command).new(options, runner: runner).call
    rescue BodyChanged, AmbiguousCheckbox, BareCarriageReturn, ClosingLinesHidden => e
      stopped(e)
    end

    # The stop for a body a subcommand found it can't edit as it should.
    def stopped(error)
      case error
      when BodyChanged then Reasons.stop(Reasons::BODY_CHANGED)
      when AmbiguousCheckbox then Reasons.stop(Reasons::AMBIGUOUS_CHECKBOX, target: error.target, lines: error.lines)
      when BareCarriageReturn
        Reasons.stop(Reasons::BARE_CARRIAGE_RETURN, pull_request: error.pull_request, lines: error.lines)
      when ClosingLinesHidden then Reasons.stop(Reasons::CLOSING_LINES_HIDDEN, pull_request: error.pull_request)
      else raise error
      end
    end

    # The ask for scripts that may not be the reviewed ones, naming their
    # checkout and changes in the session alone.
    def unreviewed(scripts)
      SkillSupport::Outcome.ask([scripts.ask], session_only: { scripts_checkout: scripts.top_level,
                                                               scripts_changes: scripts.changes.map(&:to_s) })
    end

    private_class_method :stopped, :unreviewed
  end
end
