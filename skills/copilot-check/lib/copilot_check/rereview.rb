# frozen_string_literal: true

require_relative 'push_check'
require_relative 'rereview_arguments'
require_relative 'review_request'
require_relative 'review_watch'

module CopilotCheck
  # skills/copilot-check/bin/rereview: Phase 5, from the push to Copilot's
  # next review. `push-check` says whether the fixes may be pushed; `request`
  # asks Copilot for a review; `watch` waits for it.
  module Rereview
    COMMANDS = { 'push-check' => PushCheck, 'request' => ReviewRequest, 'watch' => ReviewWatch }.freeze

    module_function

    def call(arguments, runner: SkillSupport::CommandRunner.new)
      options = RereviewArguments.parse(arguments)
      COMMANDS.fetch(options.command).new(options, runner: runner).call
    end
  end
end
