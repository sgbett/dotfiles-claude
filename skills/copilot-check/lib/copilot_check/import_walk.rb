# frozen_string_literal: true

require 'set'
require_relative 'claude_links'
require_relative 'import_parser'
require_relative 'import_sources'
require_relative 'import_targets'
require_relative 'import_tree'
require_relative 'protected_paths'

module CopilotCheck
  # What the base's instruction files (ImportSources) import, as Claude
  # Code follows the imports: read from the base commit through GitHub, so
  # the pull request can't alter them, as one recursive tree and then each
  # file as a blob (ImportTree). Only the base's imports matter: a pull
  # request that adds one changes an instruction file, which is held
  # already.
  class ImportWalk
    # Claude Code follows imports at most four hops from an instruction
    # file, so an import in a file four hops away is one it doesn't follow,
    # or one this and Claude Code count differently.
    MAX_HOPS = 4
    MAX_FILE_READS = ImportTree::MAX_FILE_READS
    HOME_PREFIX = ImportTargets::HOME_PREFIX

    # Each case an import graph can't be completed for, as Result#gaps name
    # them: an import of a file the base has, in a file MAX_HOPS hops away;
    # a submodule on an import's path, or where Claude Code looks for
    # instruction files; a linked .claude or rules directory it can't
    # follow into the repository; a file that isn't UTF-8; an import from
    # the home directory when the environment names none; a tree GitHub
    # cut off; a base needing more than MAX_FILE_READS reads; and a file
    # giving more than ImportParser::MAX_CANDIDATES candidates.
    TOO_DEEP = 'past_four_hops'
    SUBMODULE = ImportTree::SUBMODULE
    LINK_UNRESOLVED = ImportSources::LINK_UNRESOLVED
    NOT_UTF_8 = ImportTree::NOT_UTF_8
    NO_HOME = 'no_home_directory'
    TRUNCATED = 'tree_truncated'
    TOO_MANY_READS = 'too_many_reads'
    TOO_MANY_CANDIDATES = 'too_many_candidates'

    # +imported+ are the repository paths imported, each link on the way
    # and its target among them, whether or not the base has them;
    # +linked+ ClaudeLinks#directories; +gaps+ each case, with its path
    # where it has one, the walk couldn't follow.
    Result = Struct.new(:imported, :linked, :gaps, keyword_init: true)

    # +github+ is the SkillSupport::Gh for +repository+'s host; +targets+
    # the ImportTargets; +user_directory+ where the user directory is in
    # the repository (ProtectedPaths), or nil.
    def initialize(github, repository, targets:, user_directory:)
      @github = github
      @repository = SkillSupport::Identifiers.repository!(repository)
      @targets = targets
      @user_directory = user_directory
    end

    # The Result for the base commit +base+.
    def walk(base)
      entries = SkillSupport::GitTree.new(@github, @repository)
                                     .entries(SkillSupport::Identifiers.commit_sha!(base), recursive: true)
      return Result.new(imported: [], linked: {}, gaps: [{ case: TRUNCATED }]) if entries.nil?

      tree = ImportTree.new(@github, @repository, entries, targets: @targets)
      links = ClaudeLinks.new(tree, entries, user_directory: @user_directory)
      follow(tree, entries, links)
      Result.new(imported: tree.protected_paths, linked: links.directories, gaps: tree.gaps)
    end

    private

    # Breadth first from the sources, so each file is followed at the
    # fewest hops it is imported in, and once for each path it is reached
    # by.
    def follow(tree, entries, links)
      links.follow
      queue = ImportSources.new(tree, entries, user_directory: @user_directory).paths.map { |path| [path, 0] }
      visited = Set.new
      queue.concat(step(tree, *queue.shift, visited)) until queue.empty?
    rescue ImportTree::ReadsExhausted
      tree.gap(TOO_MANY_READS)
    end

    # The paths to follow next, with their hops, from the files +path+
    # names at +hops+ hops.
    def step(tree, path, hops, visited)
      tree.files(path).flat_map do |file|
        next [] unless visited.add?([ProtectedPaths.key(file['path']), ProtectedPaths.key(path)])

        imports(tree, file, [path, file['path']].uniq, hops).map { |target| [target, hops + 1] }
      end
    end

    # The repository paths +file+, read at +hops+ hops, imports, each
    # resolved from every path in +paths+, those it was reached by and its
    # own, as whether Claude Code resolves an import from a link's path or
    # its target's isn't documented. Those of a file MAX_HOPS hops away are
    # protected but not followed.
    def imports(tree, file, paths, hops)
      targets = targets(tree, file, paths)
      return targets if hops < MAX_HOPS

      targets.each { |target| tree.protect(target) }
      tree.gap(TOO_DEEP, file['path']) if targets.any? { |target| tree.present?(target) }
      []
    end

    def targets(tree, file, paths)
      found = candidates(tree, file)
      tree.gap(NO_HOME, file['path']) if !@targets.home? && found.any? { |raw| raw.start_with?(HOME_PREFIX) }
      found.flat_map { |raw| paths.flat_map { |path| @targets.import(path, raw) } }.uniq
    end

    def candidates(tree, file)
      ImportParser.imports(tree.text(file) || '')
    rescue ImportParser::TooManyCandidates
      tree.gap(TOO_MANY_CANDIDATES, file['path'])
    end
  end
end
