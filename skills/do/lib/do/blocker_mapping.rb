# frozen_string_literal: true

require_relative 'records'

module Do
  # The "blocked by" links in IssueQuery's data of the issue, or of a
  # sub-issue, whose blockers are only counted, never named. GitHub's count
  # of the open ones decides, as it has no page limit, raised to the open
  # ones it lists should the two disagree. The list otherwise only names them,
  # so a node that came back null or partial, as for a blocker the viewer
  # can't see, isn't named, never a failure that would hide a stop; nor is
  # one whose repository's name isn't a name's shape, as the name is
  # printed.
  class BlockerMapping
    OPEN = 'OPEN'

    def initialize(node)
      @node = node
      @listed = Array(node.dig('blockedBy', 'nodes'))
    end

    def fields
      { open_blockers: open_blockers, blockers: @listed.filter_map { |blocker| blocker(blocker) } }
    end

    def open_blockers
      [counted, listed_open].max
    end

    private

    def counted
      count = @node.dig('issueDependenciesSummary', 'blockedBy')
      return count if count.is_a?(Integer)

      raise SkillSupport::UnexpectedResponse, 'the issue query returned no count of open blockers'
    end

    # Counted before any is skipped: an open one that can't be named still
    # blocks.
    def listed_open
      @listed.count { |blocker| blocker.is_a?(Hash) && blocker['state'] == OPEN }
    end

    def blocker(node)
      return unless node.is_a?(Hash) && node['number'].is_a?(Integer) && node['state'].is_a?(String)

      repository = repository(node['repository'])
      Blocker.new(number: node['number'], state: node['state'], repository: repository) if repository
    end

    def repository(node)
      name, owner = node.is_a?(Hash) ? [node['nameWithOwner'], node.dig('owner', 'login')] : []
      return unless [name, owner].all?(String) && SkillSupport::Identifiers::REPOSITORY.match?(name)

      Repository.new(name_with_owner: name, owner: owner, visibility: node['visibility'])
    end
  end
end
