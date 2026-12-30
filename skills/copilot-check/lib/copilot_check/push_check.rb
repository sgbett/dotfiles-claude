# frozen_string_literal: true

require_relative 'checkout_repository'
require_relative 'pull_request_view'
require_relative 'reasons'

module CopilotCheck
  # `rereview push-check --pr N`: Phase 4 step 2, just before each push.
  # setup's own check holds only for the moment it ran: with auto-merge
  # turned on since, the push would merge on green with nobody looking. One
  # that has already merged the pull request reads as off again, so the pull
  # request must still be open too.
  class PushCheck
    # +options+ are RereviewArguments' Options.
    def initialize(options, runner:)
      @options = options
      @runner = runner
    end

    def call
      pull_request = PullRequestView.new(@runner, CheckoutRepository.resolve(@runner)).fetch(@options.pr)
      fields = { pull_request: { number: @options.pr, state: pull_request.state,
                                 auto_merge: pull_request.auto_merge } }
      return Reasons.stop(Reasons::PUSH_UNSAFE, **fields) if pull_request.auto_merge || !pull_request.open?

      SkillSupport::Outcome.proceed(**fields)
    end
  end
end
