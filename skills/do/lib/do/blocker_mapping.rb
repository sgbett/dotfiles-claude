# frozen_string_literal: true

require_relative 'records'

module Do
  # The issue's "blocked by" links in IssueQuery's data. GitHub's count of
  # the open ones decides, as it has no page limit; the list only names
  # them, so a node that came back null or partial, as for a blocker the
  # viewer can't see, is skipped, never a failure that would hide a stop;
  # so is one whose repository's name isn't a name's shape, as the name is
  # printed.
  class BlockerMapping
    def initialize(node)
      @node = node
    end

    def fields
      { open_blockers: open_blockers,
        blockers: Array(@node.dig('blockedBy', 'nodes')).filter_map { |blocker| blocker(blocker) } }
    end

    private

    def open_blockers
      count = @node.dig('issueDependenciesSummary', 'blockedBy')
      return count if count.is_a?(Integer)

      raise SkillSupport::UnexpectedResponse, 'the issue query returned no count of open blockers'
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
