# frozen_string_literal: true

require 'set'
require_relative 'import_parser'
require_relative 'import_tree'
require_relative 'protected_paths'

module CopilotCheck
  # What the base's instruction files import, as Claude Code follows the
  # imports: read from the base commit through GitHub, so the pull request
  # can't alter them, as one recursive tree and then each file as a blob
  # (ImportTree). The instruction files, at any depth, are each CLAUDE.md,
  # CLAUDE.local.md and AGENTS.md (.claude/CLAUDE.md and .claude/AGENTS.md
  # among them) and each .md file under a .claude/rules/; with the user
  # directory's root (UserDirectory), each that would be one as
  # .claude/<path> too. Only the base's imports matter: a pull request that
  # adds one changes an instruction file, which is held already.
  class ImportWalk
    # Claude Code follows imports at most four hops from an instruction
    # file, so an import in a file four hops away is one it doesn't follow,
    # or one this and Claude Code count differently.
    MAX_HOPS = 4
    MAX_FILE_READS = ImportTree::MAX_FILE_READS
    RULES = ProtectedPaths.key(SkillSupport::InstructionFiles::RULES_DIRECTORY).freeze
    RULE_EXTENSION = SkillSupport::InstructionFiles::RULE_EXTENSION.downcase

    # Each case an import graph can't be completed for, as Result#gaps name
    # them: an import in a file MAX_HOPS hops away, a submodule on an
    # import's path, a file that isn't UTF-8, a tree GitHub cut off, and a
    # base needing more than MAX_FILE_READS reads.
    TOO_DEEP = 'past_four_hops'
    SUBMODULE = ImportTree::SUBMODULE
    NOT_UTF_8 = ImportTree::NOT_UTF_8
    TRUNCATED = 'tree_truncated'
    TOO_MANY_READS = 'too_many_reads'

    # +imported+ are the repository paths imported, each link on the way
    # and its target among them, whether or not the base has them; +gaps+
    # each case, with its path where it has one, the walk couldn't follow.
    Result = Struct.new(:imported, :gaps, keyword_init: true)

    # +github+ is the SkillSupport::Gh for +repository+'s host; +targets+
    # the ImportTargets; +user_directory_root+ whether Claude Code loads the
    # repository's root as a .claude directory.
    def initialize(github, repository, targets:, user_directory_root:)
      @github = github
      @repository = SkillSupport::Identifiers.repository!(repository)
      @targets = targets
      @user_directory_root = user_directory_root
    end

    # The Result for the base commit +base+.
    def walk(base)
      entries = SkillSupport::GitTree.new(@github, @repository)
                                     .entries(SkillSupport::Identifiers.commit_sha!(base), recursive: true)
      return Result.new(imported: [], gaps: [{ case: TRUNCATED }]) if entries.nil?

      tree = ImportTree.new(@github, @repository, entries, targets: @targets)
      follow(tree, entries.select { |entry| source?(entry) }.map { |entry| [entry['path'], 0] }.sort)
      Result.new(imported: tree.protected_paths, gaps: tree.gaps)
    end

    private

    # Breadth first from +queue+, each a path and its hops, so each file is
    # followed at the fewest hops it is imported in, and once for each path
    # it is reached by.
    def follow(tree, queue)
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
    # its target's isn't documented.
    def imports(tree, file, paths, hops)
      text = tree.text(file)
      return [] unless text

      found = ImportParser.imports(text)
      return [] if found.empty?
      return tree.gap(TOO_DEEP, file['path']) if hops >= MAX_HOPS

      found.flat_map { |raw| paths.flat_map { |path| @targets.import(path, raw) } }.uniq
    end

    def source?(entry)
      SkillSupport::TreeEntry.file?(entry) &&
        (instruction_file?(entry['path']) ||
         (@user_directory_root && instruction_file?("#{ProtectedPaths::CLAUDE_DIRECTORY}/#{entry['path']}")))
    end

    # Compared as a file system may open the name, so that a file Claude
    # Code may load as one is read as one.
    def instruction_file?(path)
      segments = ProtectedPaths.key(path)
      SkillSupport::InstructionFiles::FILE_NAMES.any? { |name| name.casecmp?(segments.last) } ||
        (segments.last.end_with?(RULE_EXTENSION) && under_rules?(segments))
    end

    def under_rules?(segments)
      segments.each_cons(RULES.length).with_index.any? do |run, index|
        run == RULES && index + RULES.length < segments.length
      end
    end
  end
end
