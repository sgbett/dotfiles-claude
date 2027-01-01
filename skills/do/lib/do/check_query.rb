# frozen_string_literal: true

require_relative 'issue_query'

module Do
  # The GraphQL behind `preflight check`: a SkillSupport::RepositoryQuery
  # that first asks for the issue's repository as GitHub names it now, with
  # its default branch.
  class CheckQuery < SkillSupport::RepositoryQuery
    ISSUE_QUERY = File.read(File.join(__dir__, 'issue_repository.graphql'))

    # +kind+ is :issue, :pull_request, :missing_issue, :missing_repository or
    # :moved; only an :issue carries the viewer's login, +repository+, the
    # repository's nameWithOwner as GitHub gives it, after any rename, and
    # +default_branch+, nil for a repository with no commits.
    Issue = Struct.new(:kind, :viewer, :repository, :default_branch, keyword_init: true)

    def self.issue_variables(repository, number)
      repository_variables(repository).merge('number' => number)
    end

    # What issue +number+ of +repository+ ("owner/repo") is, as an Issue.
    def issue(repository, number)
      data = @github.graphql(ISSUE_QUERY, self.class.issue_variables(repository, number))
      home = canonical_name(data['repository'])
      Issue.new(kind: kind(data.dig('repository', 'issueOrPullRequest'), home), viewer: data.dig('viewer', 'login'),
                repository: home, default_branch: data.dig('repository', 'defaultBranchRef', 'name'))
    rescue SkillSupport::GraphqlError => e
      kind = IssueQuery.missing_kind(e.errors)
      raise unless kind

      Issue.new(kind: kind)
    end

    private

    def canonical_name(node)
      name = node['nameWithOwner'] if node.is_a?(Hash)
      raise SkillSupport::UnexpectedResponse, 'the issue query returned a nameless repository' unless name

      SkillSupport::Identifiers.repository!(name)
    end

    def kind(node, home)
      case node.is_a?(Hash) && node['__typename']
      when 'PullRequest' then :pull_request
      when 'Issue' then node.dig('repository', 'nameWithOwner').to_s.casecmp?(home) ? :issue : :moved
      else raise SkillSupport::UnexpectedResponse, 'the issue query returned neither an issue nor a pull request'
      end
    end
  end
end
