# frozen_string_literal: true

module Do
  # Whether a repository has CI on pull requests into a base branch: the
  # latest pull request merged into it had at least one check on its head,
  # as GitHub's status check rollup gives it, check runs and commit statuses
  # together. The rollup is what `gh pr checks` lists, so this agrees with
  # /copilot-check's promotion gate; REST check runs would not, as they list
  # the Copilot reviewer's own run, and every repository with the Copilot
  # signal would read as having CI. GitHub can't sort pull requests by merge
  # time, so the latest merge is the latest among a page of recently updated
  # merged pull requests, not the first one listed. Anyone who can comment
  # can make an older merged pull request recently updated, so enough such
  # comments could push the latest merge off the page; either wrong answer
  # only opens a draft or a ready pull request. A base with none merged into
  # it has no CI to report.
  class CiSignal
    QUERY = File.read(File.join(__dir__, 'ci_signal.graphql'))
    HEADLESS = 'a merged pull request came back without its head'
    UNCOUNTED = "a merged pull request's head came back without its count of checks"

    # +pull_request+ is the number of the merged pull request read, nil when
    # there was none.
    Result = Struct.new(:present, :pull_request, keyword_init: true)

    def self.variables(repository, base)
      owner, name = SkillSupport::Identifiers.repository!(repository).split('/')
      { 'owner' => owner, 'name' => name, 'base' => base }
    end

    # +github+ is the SkillSupport::Gh to read through, which fixes the host.
    def initialize(github)
      @github = github
    end

    # The Result for pull requests into +repository+'s ("owner/repo") branch
    # +base+. GitHub gives every DateTime as ISO 8601 in UTC, so mergedAt
    # sorts as a string; a tie goes to the greater number.
    def read(repository, base:)
      latest = merged(@github.graphql(QUERY, self.class.variables(repository, base)))
               .max_by { |node| node.values_at('mergedAt', 'number') }
      return Result.new(present: false, pull_request: nil) unless latest

      Result.new(present: checks_on_head(latest).positive?, pull_request: latest['number'])
    end

    private

    def merged(data)
      repository = data['repository']
      raise SkillSupport::UnexpectedResponse, 'the CI query returned no repository' unless repository.is_a?(Hash)

      nodes = repository.dig('pullRequests', 'nodes')
      unless nodes.is_a?(Array) && nodes.all?(Hash)
        raise SkillSupport::UnexpectedResponse, 'the merged pull requests came back as something other than a list'
      end
      unless nodes.all? { |node| node['number'].is_a?(Integer) && node['mergedAt'].is_a?(String) }
        raise SkillSupport::UnexpectedResponse, 'a merged pull request came back without its number or merge time'
      end

      nodes
    end

    # A head whose rollup is null has had no check at all; any other shape,
    # a missing rollup included, is an answer this can't read, never a guess
    # that there were none.
    def checks_on_head(node)
      rollup = head_commit(node).fetch('statusCheckRollup') { raise SkillSupport::UnexpectedResponse, UNCOUNTED }
      return 0 if rollup.nil?

      count = rollup.dig('contexts', 'totalCount') if rollup.is_a?(Hash)
      raise SkillSupport::UnexpectedResponse, UNCOUNTED unless count.is_a?(Integer)

      count
    end

    def head_commit(node)
      heads = node.dig('commits', 'nodes')
      head = heads.last['commit'] if heads.is_a?(Array) && heads.last.is_a?(Hash)
      raise SkillSupport::UnexpectedResponse, HEADLESS unless head.is_a?(Hash)

      head
    end
  end
end
