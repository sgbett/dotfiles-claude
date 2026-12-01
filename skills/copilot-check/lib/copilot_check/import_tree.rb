# frozen_string_literal: true

require_relative 'blob_texts'
require_relative 'import_targets'
require_relative 'protected_paths'

module CopilotCheck
  # A base commit's tree as ImportWalk goes through it: the entries a path
  # names, following symlinks one segment at a time, with every path on the
  # way protected, and whatever a link leads to, there or not, protected
  # whole (#subtrees); and each file's text (BlobTexts). Where a path
  # can't be followed, it records the case (SUBMODULE, NOT_UTF_8,
  # TOO_MANY_LINKS), and it counts what the walk goes through (#visit!) on
  # its WalkBudget.
  class ImportTree
    # As a file system gives up on a chain of links (ELOOP).
    MAX_LINKS = 40
    SUBMODULE = 'submodule'
    NOT_UTF_8 = 'not_utf_8'
    TOO_MANY_LINKS = 'too_many_links'
    SEPARATOR = '/'
    # The repository's root, as a link to it reaches it.
    ROOT = { 'path' => '', 'mode' => '040000', 'type' => 'tree' }.freeze

    attr_reader :gaps

    # +entries+ are the recursive tree's (SkillSupport::TreeEntry), of
    # +repository+ on +github+'s host; +targets+ the ImportTargets a link's
    # target resolves through.
    def initialize(github, repository, entries, targets:)
      @budget = WalkBudget.new
      @blobs = BlobTexts.new(github, repository, @budget)
      @keyed = entries.map { |entry| [ProtectedPaths.key(entry['path']), entry] }
      @entries = @keyed.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      @targets = targets
      @protected = {}
      @gaps = []
      @subtrees = {}
    end

    # Every path reached through a link, each to be protected with all
    # that is under it.
    def subtrees
      @subtrees.keys
    end

    # Protects +path+ with everything under it, as reached through a link.
    def protect_whole(path)
      @subtrees[path] = true
    end

    # Counts one more thing the walk goes through.
    def visit!
      @budget.spend(WalkBudget::VISITS)
    end

    # Every path protected so far, each once.
    def protected_paths
      @protected.values
    end

    def protect(path)
      @protected[ProtectedPaths.key(path)] ||= path
    end

    # Records a case the walk can't follow, with the path it stopped at
    # where there is one, and gives nothing to follow.
    def gap(case_name, path = nil)
      gap = { case: case_name, path: path }.compact
      @gaps << gap unless @gaps.include?(gap)
      []
    end

    # The files +path+ names, protecting it, and each link on the way with
    # its target. A path the base lacks names none and isn't followed, so
    # a pull request that adds it is held; a directory protects its path
    # and goes no further.
    def files(path)
      reachable(path).select { |entry| SkillSupport::TreeEntry.file?(entry) }
    end

    # The directories +path+ names, as files does.
    def directories(path)
      reachable(path).select { |entry| SkillSupport::TreeEntry.directory?(entry) }
    end

    # The entries +path+ names, files and directories alike, as files does;
    # ROOT for ''.
    def reachable(path, links = 0)
      return [ROOT] if path.empty?

      protect(path)
      reach(path.split(SEPARATOR), 0, links)
    end

    # The entries below the directory at +path+, a path the tree lists.
    def below(path)
      prefix = ProtectedPaths.key(path)
      @keyed.filter_map do |key, entry|
        entry if key.length > prefix.length && key.first(prefix.length) == prefix
      end
    end

    # Whether +path+ may name something in the tree: it does, or a link or
    # submodule on its way may lead anywhere.
    def present?(path)
      segments = path.split(SEPARATOR)
      segments.each_index.any? do |index|
        @entries.fetch(ProtectedPaths.key(segments.first(index + 1).join(SEPARATOR)), []).any? do |entry|
          index == segments.length - 1 || SkillSupport::TreeEntry.link?(entry) ||
            SkillSupport::TreeEntry.submodule?(entry)
        end
      end
    end

    # +entry+'s text, or nil when it isn't UTF-8; read on +budget+
    # (WalkBudget).
    def text(entry, budget: WalkBudget::FILE_READS)
      @blobs.text(entry['sha'], budget) || gap(NOT_UTF_8, entry['path']).first
    end

    private

    # The entries reached from those at the first +index+ + 1 of +segments+.
    def reach(segments, index, links)
      @entries.fetch(ProtectedPaths.key(segments.first(index + 1).join(SEPARATOR)), []).flat_map do |entry|
        reached(entry, segments, index, links)
      end
    end

    def reached(entry, segments, index, links)
      last = index == segments.length - 1
      return gap(SUBMODULE, entry['path']) if SkillSupport::TreeEntry.submodule?(entry)
      return through_link(entry, segments.drop(index + 1), links) if SkillSupport::TreeEntry.link?(entry)
      return [entry] if last
      return reach(segments, index + 1, links) if SkillSupport::TreeEntry.directory?(entry)

      []
    end

    # A link that leads out of the repository reaches nothing, as no pull
    # request changes what it leads to but by changing the link. One that
    # leads to the root isn't protected whole here, as an import's prefix
    # can name it; ClaudeLinks protects it where Claude Code loads it.
    def through_link(link, rest, links)
      protect(link['path'])
      return gap(TOO_MANY_LINKS, link['path']) if links >= MAX_LINKS

      target = text(link, budget: WalkBudget::LINK_READS)
      return [] unless target

      @targets.link(link['path'], target).flat_map do |resolved|
        reached = [*resolved.split(SEPARATOR), *rest].join(SEPARATOR)
        protect_whole(reached) unless reached.empty?
        reachable(reached, links + 1)
      end
    end
  end
end
