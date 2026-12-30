# frozen_string_literal: true

require_relative 'reason_messages'

module CopilotCheck
  # Every reason /copilot-check's scripts can stop or ask for, and every
  # reason promote-check's verdict can hold a draft for, each with its
  # message. A message is a constant, so no GitHub text can reach one;
  # whatever the lead needs travels beside it in validated fields, or, for
  # stop_naming, in the message itself once checked against a constant list.
  module Reasons
    NOT_A_PULL_REQUEST_NUMBER = :not_a_pull_request_number
    CHAINED_WITHOUT_NUMBER = :chained_without_number
    PULL_REQUEST_NOT_OPEN = :pull_request_not_open
    PULL_REQUEST_AUTO_MERGE = :pull_request_auto_merge
    NO_PULL_REQUEST_CHECKOUT = :no_pull_request_checkout
    CHECKOUT_PATH_UNSAFE = :checkout_path_unsafe
    CHECKOUT_MISMATCH = :checkout_mismatch
    CHECKOUT_RUNS_SCRIPTS = :checkout_runs_scripts
    NO_UPSTREAM = :no_upstream
    PUSH_REMOTE_NOT_HEAD_REPOSITORY = :push_remote_not_head_repository
    CHECKOUT_NOT_AT_HEAD = :checkout_not_at_head
    RULES_SOURCE_UNSAFE = :rules_source_unsafe
    FORK_PULL_REQUEST = :fork_pull_request
    SCRIPTS_UNREVIEWED = SkillSupport::ScriptsCheckout::REASON
    COPILOT_ID_CHANGED = :copilot_id_changed
    COPILOT_UNRECOGNISED = :copilot_unrecognised
    THREADS_OVERFLOW = :threads_overflow
    PUSH_UNSAFE = :push_unsafe
    COPILOT_TIMEOUT = :copilot_timeout
    COPILOT_REQUEST_REFUSED = :copilot_request_refused
    HEAD_CHANGED = :head_changed
    HEAD_UNREADABLE = :head_unreadable
    READY_STATE_UNEXPECTED = :ready_state_unexpected

    # The thread fetch's stops (Threads), which leave nothing to judge.
    THREAD_STOPS = [COPILOT_ID_CHANGED, COPILOT_UNRECOGNISED, THREADS_OVERFLOW].freeze
    # setup's whole enum: an argument that names no pull request, chained
    # alone, a pull request that isn't open or that auto-merge would merge on
    # a push, a checkout the run can't work in (PullRequestCheckout), the
    # asks on a fork's and on scripts that may not be the reviewed ones, a
    # rules source whose path isn't safe on Phase 6's command line, and
    # Copilot's latest review under another id.
    SETUP = [NOT_A_PULL_REQUEST_NUMBER, CHAINED_WITHOUT_NUMBER, PULL_REQUEST_NOT_OPEN, PULL_REQUEST_AUTO_MERGE,
             NO_PULL_REQUEST_CHECKOUT, CHECKOUT_PATH_UNSAFE, CHECKOUT_MISMATCH, CHECKOUT_RUNS_SCRIPTS, NO_UPSTREAM,
             PUSH_REMOTE_NOT_HEAD_REPOSITORY, CHECKOUT_NOT_AT_HEAD, FORK_PULL_REQUEST, SCRIPTS_UNREVIEWED,
             RULES_SOURCE_UNSAFE, COPILOT_ID_CHANGED].freeze
    # threads': `fetch` and `resolve` stop only where the thread fetch does.
    THREADS = THREAD_STOPS
    # rereview's: `push-check` stops on a pull request with auto-merge on or
    # no longer open, `request` when GitHub refuses to request Copilot's
    # review other than for one already pending, and `watch` on Copilot's
    # latest review under another id, or on none newer within 15 minutes.
    REREVIEW = [PUSH_UNSAFE, COPILOT_REQUEST_REFUSED, COPILOT_ID_CHANGED, COPILOT_TIMEOUT].freeze
    # promote-check's whole enum of stops: `check` stops only where the
    # thread fetch does, and `verify` on anything but the head it was given,
    # open, ready and without auto-merge.
    PROMOTE_CHECK = (THREAD_STOPS + [HEAD_CHANGED, HEAD_UNREADABLE, READY_STATE_UNEXPECTED]).freeze
    # Every reason a script can stop or ask for.
    ALL = (SETUP | THREADS | REREVIEW | PROMOTE_CHECK).freeze

    # Why promote-check's verdict holds a draft: Phase 6's conditions, in its
    # order, each named for how it fails.
    HOLD = %i[not_open not_a_draft no_draft_flow merge_not_owners_step not_draft_at_start rules_sources_changed
              not_converged
              local_head_differs copilot_not_on_head todo_threads unanswered_reviews review_bodies_unread
              not_viewers_own from_fork files_unlisted protected_paths_changed import_graph_incomplete no_checks
              checks_pending
              checks_cancelled undocumented_failures not_mergeable auto_merge_on].freeze

    module_function

    def stop(reason, **fields)
      SkillSupport::Outcome.stop(reason, MESSAGES.fetch(reason), **fields)
    end

    # A stop whose message names +value+. The caller must have checked
    # +value+ against a constant list, as it reaches the message.
    def stop_naming(reason, value, **fields)
      SkillSupport::Outcome.stop(reason, format(MESSAGES.fetch(reason), value: value), **fields)
    end

    # One entry of an ask's list; +details+ carries what the answer needs.
    def ask(reason, **details)
      { reason: reason, message: MESSAGES.fetch(reason), **details }
    end

    # One entry of a HOLD verdict's reasons.
    def hold(reason)
      raise ArgumentError, "#{reason} is not a reason to hold" unless HOLD.include?(reason)

      { reason: reason.to_s, message: MESSAGES.fetch(reason) }
    end
  end
end
