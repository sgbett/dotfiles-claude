# frozen_string_literal: true

require_relative 'promote_check_arguments'
require_relative 'promotion_gate'
require_relative 'ready_verification'

module CopilotCheck
  # skills/copilot-check/bin/promote-check: Phase 6's promotion gate. `check`
  # gives the verdict on marking a converged draft ready, PROMOTE or HOLD
  # with every reason; `verify`, once the lead has marked it ready, checks
  # that its head is still the commit `check` judged.
  module PromoteCheck
    module_function

    # +environment+ gives `check` the user directory (UserDirectory).
    def call(arguments, runner: SkillSupport::CommandRunner.new, environment: ENV)
      options = PromoteCheckArguments.parse(arguments)
      return ReadyVerification.new(options, runner: runner).call if options.command == 'verify'

      PromotionGate.new(options, runner: runner, environment: environment).call
    end
  end
end
