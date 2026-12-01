# frozen_string_literal: true

require_relative 'local_roots'
require_relative 'tree_index'
require_relative 'walk_budget'

module CopilotCheck
  # Where a symlink's target leads as a file system resolves it: each
  # segment in turn from the link's directory, or from the worktree root
  # an absolute target names, a link among them followed before a .. after
  # it, so that alias/../x, alias a link to dir/sub, is dir/x, where
  # ImportTargets, reading the .. as written, makes it x. Every entry a
  # segment may name is carried on, case variants and all, and every
  # directory and link passed through is protected, as one put in its
  # place would move what loads. Each link passed through is a visit on
  # the WalkBudget, which bounds the fan-out.
  class PhysicalTargets
    SEPARATOR = '/'
    CURRENT = '.'
    PARENT = '..'

    # +tree+ is the ImportTree, which reads each link's target and
    # protects it; +index+ its TreeIndex; +roots+ the LocalRoots.
    def initialize(tree, index, roots)
      @tree = tree
      @index = index
      @roots = roots
    end

    # The repository paths +target+, +link+'s target, leads to; none for
    # an absolute one outside every worktree root. Where it climbs out of
    # the repository, the rest is read as written through the roots, as
    # nothing outside the repository is in the tree.
    def resolve(link, target, links)
      parts = target.split(SEPARATOR)
      starts = if target.start_with?(SEPARATOR)
                 @roots.within(target).map { |rest| [[], rest] }
               else
                 [[link['path'].split(SEPARATOR)[0...-1], parts]]
               end
      starts.flat_map { |segments, rest| walk(segments, rest, links) }.uniq
    end

    private

    # The paths reached from +start+, a path's segments in the repository,
    # by +parts+, a part at a time, the paths reached so far each kept once,
    # as case variants of one path reach the same entries.
    def walk(start, parts, links)
      left = []
      reached = parts.each_with_index.inject([start]) do |paths, (part, index)|
        paths.flat_map do |segments|
          next step(segments, part, links) unless part == PARENT && segments.empty?

          left.concat(leaving(parts.drop(index + 1), links))
          []
        end.uniq
      end
      left + reached.map { |segments| segments.join(SEPARATOR) }
    end

    # +segments+ moved on by +part+, which isn't a .. above the root.
    def step(segments, part, links)
      case part
      when '', CURRENT then [segments]
      when PARENT then [segments[0...-1]]
      else through([*segments, part], links)
      end
    end

    # Where +parts+, after a .. above the root, lead back into the
    # repository, from each root's parent, as an absolute target does.
    def leaving(parts, links)
      @tree.visit!
      @roots.back_in([PARENT, *parts].join(SEPARATOR)).flat_map { |rest| walk([], rest, links) }
    end

    # Where +segments+ lead: themselves where the tree has nothing there,
    # each entry's own path, and where each link among them leads.
    def through(segments, links)
      @tree.protect(segments.join(SEPARATOR))
      entries = @index.at(segments)
      return [segments] if entries.empty?

      entries.flat_map do |entry|
        SkillSupport::TreeEntry.link?(entry) ? linked(entry, links) : [entry['path'].split(SEPARATOR)]
      end.uniq
    end

    def linked(link, links)
      return @tree.gap(ImportTree::TOO_MANY_LINKS, link['path']) if links >= ImportTree::MAX_LINKS

      @tree.visit!
      target = @tree.text(link, budget: WalkBudget::LINK_READS)
      return [] unless target

      resolve(link, target, links + 1).map { |path| path.split(SEPARATOR) }
    end
  end
end
