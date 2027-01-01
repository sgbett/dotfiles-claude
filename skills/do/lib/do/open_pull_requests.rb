# frozen_string_literal: true

require_relative 'reasons'
require_relative 'records'

module Do
  # The pull requests open into this repository from a branch of a given
  # name that `record closes --branch` may bring into line: those
  # SkillSupport::BranchPullRequests takes as on the branch, as `preflight
  # check` does, each with its author's trust. Each also comes with its
  # base, GitHub's closing list and the part of it linked by hand rather
  # than through the body, read before any write, since GitHub updates them
  # some time after an edit.
  class OpenPullRequests
    QUERY = File.read(File.join(__dir__, 'open_pull_requests.graphql'))

    # +closing_references+ are the issues GitHub closes when it merges,
    # however they were linked, and +linked_references+ those linked by
    # hand, such as from the sidebar, which no edit of the body unlinks.
    Entry = Struct.new(:number, :base, :closing_references, :linked_references, keyword_init: true)

    # An issue on GitHub's closing list, +repository+ its nameWithOwner.
    ClosingReference = Struct.new(:repository, :number, keyword_init: true) do
      # Whether it is +record+, an IssueRecord; GitHub compares repository
      # names ignoring case.
      def names?(record)
        number == record.number && repository.casecmp?(record.repository.name_with_owner)
      end
    end

    def self.variables(repository, branch)
      owner, name = SkillSupport::Identifiers.repository!(repository).split('/')
      { 'owner' => owner, 'name' => name, 'branch' => branch }
    end

    # Those open on +branch+ for the issue +view+ (IssueView) reads, through
    # +github+; +push_repositories+ are those the push remote's URLs
    # resolved to (SkillSupport::PushRemote). Raises IncompleteResults when
    # they, or either closing list of one on the branch, overflow a page.
    def self.read(github, view, branch, push_repositories:)
      data = github.graphql(QUERY, variables(view.query.repository.name_with_owner, branch))
      nodes = SkillSupport::Pagination.ensure_complete!(data, 'repository', 'pullRequests').fetch('nodes')
      new(nodes, view, push_repositories: push_repositories)
    end

    def initialize(nodes, view, push_repositories:)
      @nodes = nodes.to_h { |node| [SkillSupport::Identifiers.issue_number!(node['number']), node] }
      pull_requests = @nodes.map { |number, node| pull_request(number, node) }
      @on_branch = SkillSupport::BranchPullRequests.new(pull_requests, push_repositories: push_repositories,
                                                                       trust: view.trust)
      @entries = @on_branch.pull_requests.map { |pull_request| entry(pull_request.number) }
    end

    # Why none of them can be brought into line against +base+, or nil: an
    # untrusted author's is open, more than one is, or the one open is into
    # another base, where its closing lines would not act as closes said.
    def refusal(base)
      return Reasons::UNTRUSTED_PULL_REQUEST if @on_branch.untrusted?
      return Reasons::SEVERAL_PULL_REQUESTS if @entries.length > 1

      Reasons::PULL_REQUEST_BASE_DIFFERS if @entries.any? { |entry| entry.base != base }
    end

    # The one open, or nil for none; only once #refusal is nil.
    def only
      @entries.first
    end

    def to_a
      @on_branch.to_a
    end

    private

    def pull_request(number, node)
      SkillSupport::PullRequest.new(number: number, author: SkillSupport::Author.from_node(node),
                                    head_repository: node.dig('headRepository', 'nameWithOwner'))
    end

    # Only for one on the branch, so a namesake elsewhere can't fail the
    # call.
    def entry(number)
      node = @nodes.fetch(number)
      Entry.new(number: number, base: base(node), closing_references: references(node, 'closingIssuesReferences'),
                linked_references: references(node, 'userLinked'))
    end

    def base(node)
      base = node['baseRefName']
      raise SkillSupport::UnexpectedResponse, 'a pull request came back without its base' unless base.is_a?(String)

      base
    end

    def references(node, list)
      SkillSupport::Pagination.ensure_complete!(node, list).fetch('nodes').map do |issue|
        repository = SkillSupport::Identifiers.repository!(issue.dig('repository', 'nameWithOwner'))
        ClosingReference.new(repository: repository, number: SkillSupport::Identifiers.issue_number!(issue['number']))
      end
    end
  end
end
