# frozen_string_literal: true

require 'set'
require_relative 'import_tree'
require_relative 'protected_paths'

module CopilotCheck
  # Every symlink at or under a .claude directory, and every link below
  # what one leads to: Claude Code loads its settings, skills, agents and
  # the rest through each, so going through each has ImportTree protect
  # whatever it leads to whole, there or not, with no plans/ exemption,
  # which only a .claude/plans/ that is no link has. Each link is gone
  # through once.
  class ClaudeLinks
    CLAUDE_DIRECTORY = ProtectedPaths.key(ProtectedPaths::CLAUDE_DIRECTORY).first

    # +tree+ is the ImportTree of +entries+; +user_directory+ where the
    # user directory is in the repository (ProtectedPaths), or nil.
    def initialize(tree, entries, user_directory:)
      @tree = tree
      @entries = entries
      @user_directory = user_directory
      @visited = Set.new
    end

    def follow
      @entries.each do |entry|
        visit(entry['path']) if SkillSupport::TreeEntry.link?(entry) && under_claude_directory?(entry['path'])
      end
    end

    private

    def visit(path)
      return unless @visited.add?(path)

      @tree.visit!
      @tree.directories(path).each do |directory|
        @tree.protect_whole(directory['path'])
        @tree.below(directory['path']).each { |below| visit(below['path']) if SkillSupport::TreeEntry.link?(below) }
      end
    end

    # Whether Claude Code may load +path+, as it is or from the user
    # directory, at or under a .claude directory.
    def under_claude_directory?(path)
      [path, ProtectedPaths.in_user_directory(path, @user_directory)].compact.any? do |each|
        ProtectedPaths.key(each).include?(CLAUDE_DIRECTORY)
      end
    end
  end
end
