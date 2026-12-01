# frozen_string_literal: true

require_relative 'reasons'
require_relative 'records'

module Do
  # The pull requests open into this repository from a branch of a given
  # name that `record closes --branch` may bring into line: those whose head
  # is in this repository, in one the viewer owns, or in one GitHub no
  # longer names (a deleted fork), which can't be shown to be elsewhere. A
  # namesake branch in anyone else's fork heads a pull request that isn't
  # /do's. Each comes with its author's trust under the Trust rule, its base
  # and GitHub's closing list, read before any write, since GitHub updates
  # that list some time after an edit.
  class OpenPullRequests
    QUERY = File.read(File.join(__dir__, 'open_pull_requests.graphql'))

    # +closing_references+ are the issues GitHub closes when it merges,
    # however they were linked.
    Entry = Struct.new(:number, :author, :verdict, :base, :closing_references, keyword_init: true)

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
    # +github+. Raises IncompleteResults when they, or the closing list of
    # one of them, overflow a page.
    def self.read(github, view, branch)
      data = github.graphql(QUERY, variables(view.query.repository.name_with_owner, branch))
      new(SkillSupport::Pagination.ensure_complete!(data, 'repository', 'pullRequests').fetch('nodes'), view)
    end

    def initialize(nodes, view)
      @view = view
      @entries = nodes.select { |node| ours?(node['headRepository']) }.map { |node| entry(node) }
    end

    # Why none of them can be brought into line against +base+, or nil: an
    # untrusted author's is open, more than one is, or the one open is into
    # another base, where its closing lines would not act as closes said.
    def refusal(base)
      return Reasons::UNTRUSTED_PULL_REQUEST unless @entries.all? { |entry| entry.verdict.trusted }
      return Reasons::SEVERAL_PULL_REQUESTS if @entries.length > 1

      Reasons::PULL_REQUEST_BASE_DIFFERS if @entries.any? { |entry| entry.base != base }
    end

    # The one open, or nil for none; only once #refusal is nil.
    def only
      @entries.first
    end

    def to_a
      @entries.map do |entry|
        { number: entry.number, author: entry.author.login, trusted: entry.verdict.trusted,
          trust_reason: entry.verdict.reason }
      end
    end

    private

    def ours?(head)
      return true if head.nil?

      head['nameWithOwner'].to_s.casecmp?(@view.query.repository.name_with_owner) || viewer_owns?(head)
    end

    def viewer_owns?(head)
      viewer = @view.query.viewer
      !viewer.nil? && head.dig('owner', 'login').to_s.casecmp?(viewer)
    end

    def entry(node)
      author = Author.from_node(node)
      Entry.new(number: SkillSupport::Identifiers.issue_number!(node['number']), author: author,
                verdict: @view.trust.here(author), base: base(node), closing_references: closing_references(node))
    end

    def base(node)
      base = node['baseRefName']
      raise SkillSupport::UnexpectedResponse, 'a pull request came back without its base' unless base.is_a?(String)

      base
    end

    def closing_references(node)
      SkillSupport::Pagination.ensure_complete!(node, 'closingIssuesReferences').fetch('nodes').map do |issue|
        repository = SkillSupport::Identifiers.repository!(issue.dig('repository', 'nameWithOwner'))
        ClosingReference.new(repository: repository, number: SkillSupport::Identifiers.issue_number!(issue['number']))
      end
    end
  end
end
