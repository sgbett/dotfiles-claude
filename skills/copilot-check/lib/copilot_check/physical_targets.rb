# frozen_string_literal: true

require_relative 'tree_index'
require_relative 'walk_budget'

module CopilotCheck
  # Where a symlink's target leads as a file system resolves it: each
  # segment in turn from the link's directory, a link among them followed
  # before a .. after it, so that alias/../x, alias a link to dir/sub, is
  # dir/x, where ImportTargets, reading the .. as written, makes it x.
  class PhysicalTargets
    SEPARATOR = '/'
    CURRENT = '.'
    PARENT = '..'

    # +tree+ is the ImportTree, which reads each link's target and
    # protects it; +index+ its TreeIndex.
    def initialize(tree, index)
      @tree = tree
      @index = index
    end

    # +target+, +link+'s target, from the link's directory a segment at a
    # time, a link among them followed before a .. after it; none where it
    # leaves the repository, is absolute, or a link on the way can't be
    # read.
    def resolve(link, target, links)
      return [] if target.start_with?(SEPARATOR)

      start = link['path'].split(SEPARATOR)[0...-1]
      segments = target.split(SEPARATOR).inject(start) do |reached, part|
        break unless reached

        step(reached, part, links)
      end
      segments ? [segments.join(SEPARATOR)] : []
    end

    private

    # +segments+ moved on by +part+; nil where that leaves the repository
    # or can't be read.
    def step(segments, part, links)
      case part
      when '', CURRENT then segments
      when PARENT then segments[0...-1] unless segments.empty?
      else followed([*segments, part], links)
      end
    end

    # +segments+, or where the link they name leads, as resolve resolves
    # it; nil where that can't be read.
    def followed(segments, links)
      link = @index.at(segments).find { |entry| SkillSupport::TreeEntry.link?(entry) }
      return segments unless link
      return if links >= ImportTree::MAX_LINKS

      @tree.protect(link['path'])
      target = @tree.text(link, budget: WalkBudget::LINK_READS)
      resolve(link, target, links + 1).first&.split(SEPARATOR) if target
    end
  end
end
