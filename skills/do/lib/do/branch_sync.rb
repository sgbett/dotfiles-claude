# frozen_string_literal: true

require_relative 'open_pull_requests'
require_relative 'pull_request_sync'
require_relative 'reasons'

module Do
  # `record closes --branch`'s way to the pull request whose closing lines
  # it brings into line: the push remote resolved as `preflight check`
  # resolves it (SkillSupport::PushRemote), the pull requests open on the branch with
  # their heads on it (OpenPullRequests), then PullRequestSync on the one
  # open. A push remote check would stop on, an untrusted author's pull
  # request, more than one, or one into another base stops the call first.
  class BranchSync
    # +options+ are RecordArguments' Options, with a branch and push remote.
    def initialize(options, runner:)
      @options = options
      @runner = runner
    end

    # The stop that ends the call, or nil, and PullRequestSync's Result,
    # nil for none open; +issue+ is the RecordIssue and +closing+ its
    # Closing.
    def call(issue, closing, into_default:)
      remote = push_remote(issue)
      return [remote_stop(remote), nil] if remote.stop_reason

      pull_requests = OpenPullRequests.read(issue.github, issue.view, @options.branch,
                                            push_repositories: remote.repositories)
      refusal = pull_requests.refusal(@options.base)
      return [Reasons.stop(refusal, pull_requests: pull_requests.to_a), nil] if refusal

      [nil, sync(issue, closing, pull_requests.only, into_default)]
    end

    private

    def push_remote(issue)
      github = issue.github
      checkout = SkillSupport::Checkout.new(@runner)
      SkillSupport::PushRemote.new(checkout: checkout, github: github, host: github.host,
                                   repository: issue.repository, forks: :writable)
                              .assess(@options.push_remote)
    end

    # As check gives it, with the URLs, the forks and gh's answer only in
    # the session.
    def remote_stop(remote)
      session = { push_urls: remote.urls, push_remote_forks: remote.forks, stderr: remote.stderr }.compact
      Reasons.stop(remote.stop_reason, push_remote: @options.push_remote, session_only: session)
    end

    def sync(issue, closing, pull_request, into_default)
      return unless pull_request

      PullRequestSync.new(issue, closing, dry_run: @options.dry_run).call(pull_request, into_default: into_default)
    end
  end
end
