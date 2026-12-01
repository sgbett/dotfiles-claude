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
  # target, protecting the link and the target; one it can't follow into
  # the repository, or a submodule there, is a case the walk can't
  # complete. Each target directory is gone through once, so links that
  # lead back into it end.
  class ImportSources
    LINK_UNRESOLVED = 'source_link_unresolved'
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
      sources + (loaded.any? { |each| source_directory?(each) } ? linked(entry, path, links) : [])
    end

    # The sources under the target of +entry+, a link at +path+.
    def linked(entry, path, links)
      return @tree.gap(ImportTree::SUBMODULE, path) if SkillSupport::TreeEntry.submodule?(entry)
      return [] unless SkillSupport::TreeEntry.link?(entry) && links < ImportTree::MAX_LINKS

      reached = @tree.reachable(path)
      return @tree.gap(LINK_UNRESOLVED, path) if reached.empty?

      unvisited(reached).flat_map { |directory| inside(directory, path, links + 1) }
    end

    # The directories among +reached+ not gone through yet.
    def unvisited(reached)
      reached.select do |target|
        SkillSupport::TreeEntry.directory?(target) && @visited.add?(ProtectedPaths.key(target['path']))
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

    # A .claude directory, or a rules directory or a directory under one.
    def source_directory?(path)
      segments = ProtectedPaths.key(path)
      segments.last(CLAUDE_DIRECTORY.length) == CLAUDE_DIRECTORY || rules_at(segments).any?
    end

    # The index just past each .claude/rules in +segments+.
    def rules_at(segments)
      segments.each_cons(RULES.length).with_index.filter_map do |run, index|
        index + RULES.length if run == RULES
      end
    end
  end
end
