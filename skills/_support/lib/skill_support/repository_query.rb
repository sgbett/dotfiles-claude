# frozen_string_literal: true

require_relative 'author'
require_relative 'errors'
require_relative 'identifiers'
require_relative 'pagination'
require_relative 'pull_request'

module SkillSupport
  # What `preflight check` asks GitHub about a repository, one query to a
  # step so that each runs only once the steps before it have passed: whether
  # a base branch exists, and the pull requests open on a branch. Values
  # travel as variables.
  class RepositoryQuery
    BASE_QUERY = File.read(File.join(__dir__, 'base_branch.graphql'))
    PULL_REQUESTS_QUERY = File.read(File.join(__dir__, 'pull_requests.graphql'))

    def self.base_variables(repository, base)
      repository_variables(repository).merge('qualifiedName' => "refs/heads/#{base}")
    end

    def self.pull_request_variables(repository, branch)
      repository_variables(repository).merge('branch' => branch)
    end

    def self.repository_variables(repository)
      owner, name = Identifiers.repository!(repository).split('/')
      { 'owner' => owner, 'name' => name }
    end

    # +github+ is the Gh for the repository's host.
    def initialize(github)
      @github = github
    end

    # The commit +repository+'s branch +base+ points to, or nil when it has
    # no such branch.
    def base_commit(repository, base)
      data = @github.graphql(BASE_QUERY, self.class.base_variables(repository, base))
      node = data['repository']
      raise UnexpectedResponse, 'the base branch query returned no repository' unless node.is_a?(Hash)
      return if node['ref'].nil?

      Identifiers.commit_sha!(node.dig('ref', 'target', 'oid'))
    end

    # The pull requests into +repository+ open from a branch named +branch+,
    # in any repository. Raises IncompleteResults when they overflow a page.
    def pull_requests(repository, branch)
      data = @github.graphql(PULL_REQUESTS_QUERY, self.class.pull_request_variables(repository, branch))
      Pagination.ensure_complete!(data, 'repository', 'pullRequests').fetch('nodes').map do |node|
        PullRequest.new(number: node['number'], author: Author.from_node(node),
                        head_repository: node.dig('headRepository', 'nameWithOwner'))
      end
    end
  end
end
