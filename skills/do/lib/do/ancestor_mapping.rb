# frozen_string_literal: true

require_relative 'records'

module Do
  # The issues above the parent in IssueQuery's data, to the top of the
  # chain: any of them could be the discovery everything beneath it waits
  # on, so each must have come back whole. A parent the viewer can't see
  # comes back null, just as at the top, and GitHub gives nothing to tell
  # the two apart: from there up, a discovery goes unseen.
  class AncestorMapping
    # How many the query reads. GitHub nests sub-issues eight levels deep, so
    # an issue has at most eight above it: its parent, then these.
    LEVELS = 7

    # +parent+ is the parent's node, nil for an issue without one.
    def initialize(parent)
      @parent = parent
    end

    # The Ancestors, nearest first. Raises IncompleteResults when the last
    # one the query reads has a parent of its own, which it only looks for.
    def ancestors
      nodes = above(@parent)
      raise SkillSupport::IncompleteResults, 'more issues are above the issue than are read' if nodes.length > LEVELS

      nodes.map { |node| ancestor(node) }
    end

    private

    def above(node)
      parent = node && node['parent']
      parent ? [parent, *above(parent)] : []
    end

    def ancestor(node)
      unless node['number'].is_a?(Integer)
        raise SkillSupport::UnexpectedResponse, 'the issue query returned an issue above the parent without its number'
      end

      Ancestor.new(number: node['number'], repository: Repository.from_node(node['repository']),
                   labels: Label.names(node))
    end
  end
end
