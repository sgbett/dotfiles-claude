# frozen_string_literal: true

require 'set'
require_relative 'import_tree'
require_relative 'protected_paths'

module CopilotCheck
  # The instruction files Claude Code loads from a base's tree, each by
  # the path it reaches it by: every CLAUDE.md, CLAUDE.local.md and
  # AGENTS.md (.claude/CLAUDE.md and .claude/AGENTS.md among them) and
  # every .md file under a .claude/rules/, at any depth, and under the
  # user directory each that would be one as .claude/<the rest>. Claude
  # Code follows symlinks, so a .claude directory, a rules directory or
  # one under it that is a link adds the instruction files under its
  # target, which ImportTree protects whole, there or not; one that leads
  # out of the repository protects only the link, as no pull request
  # changes what it leads to but by changing the link. A submodule there
  # is a case the walk can't complete. A directory is gone through once
  # for each path it is reached by and each part it is reached as, a
  # .claude directory or a rules one, as an import in it resolves from the
  # path it is reached by; links that lead back into it end at the
  # 40-link limit or ImportTree's visit cap.
  class ImportSources
    SEPARATOR = '/'
    CLAUDE_DIRECTORY = ProtectedPaths.key(ProtectedPaths::CLAUDE_DIRECTORY).freeze
    RULES = ProtectedPaths.key(SkillSupport::InstructionFiles::RULES_DIRECTORY).freeze
    RULE_EXTENSION = SkillSupport::InstructionFiles::RULE_EXTENSION.downcase

    # +tree+ is the ImportTree of +entries+; +user_directory+ where the
    # user directory is in the repository (ProtectedPaths), or nil.
    def initialize(tree, entries, user_directory:)
      @tree = tree
      @entries = entries
      @user_directory = user_directory
      @visited = Set.new
    end

    def paths
      @entries.flat_map { |entry| from(entry, entry['path'], 0) }.uniq.sort
    end

    private

    # The sources +entry+ gives, reached at +path+ through +links+ links.
    def from(entry, path, links)
      loaded = loaded(path)
      sources = SkillSupport::TreeEntry.file?(entry) && loaded.any? { |each| instruction_file?(each) } ? [path] : []
      part = loaded.filter_map { |each| part(each) }.first
      sources + (part ? linked(entry, path, part, links) : [])
    end

    # The sources under the target of +entry+, a link at +path+ reached as
    # +part+.
    def linked(entry, path, part, links)
      return @tree.gap(ImportTree::SUBMODULE, path) if SkillSupport::TreeEntry.submodule?(entry)
      return [] unless SkillSupport::TreeEntry.link?(entry) && links < ImportTree::MAX_LINKS

      directories = @tree.directories(path).select { |directory| @visited.add?([path, directory['path'], part]) }
      directories.flat_map do |directory|
        @tree.visit!
        inside(directory, path, links + 1)
      end
    end

    # The sources under +directory+, reached at +path+.
    def inside(directory, path, links)
      depth = directory['path'].split(SEPARATOR).length
      @tree.below(directory['path']).flat_map do |below|
        from(below, [path, *below['path'].split(SEPARATOR).drop(depth)].join(SEPARATOR), links)
      end
    end

    # +path+ as Claude Code may load it: as it is, and from the user
    # directory.
    def loaded(path)
      [path, ProtectedPaths.in_user_directory(path, @user_directory)].compact
    end

    # Compared as a file system may open the name, so that a file Claude
    # Code may load as one is read as one.
    def instruction_file?(path)
      segments = ProtectedPaths.key(path)
      SkillSupport::InstructionFiles::FILE_NAMES.any? { |name| name.casecmp?(segments.last) } ||
        (segments.last.end_with?(RULE_EXTENSION) && rules_at(segments).any? { |index| index < segments.length })
    end

    # What part +path+ plays where Claude Code looks for instruction
    # files: a .claude directory, a rules directory or one under it, or
    # neither (nil).
    def part(path)
      segments = ProtectedPaths.key(path)
      return :rules if rules_at(segments).any?

      :claude if segments.last(CLAUDE_DIRECTORY.length) == CLAUDE_DIRECTORY
    end

    # The index just past each .claude/rules in +segments+.
    def rules_at(segments)
      segments.each_cons(RULES.length).with_index.filter_map do |run, index|
        index + RULES.length if run == RULES
      end
    end
  end
end
