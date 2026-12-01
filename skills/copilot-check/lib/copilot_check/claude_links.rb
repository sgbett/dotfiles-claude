# frozen_string_literal: true

require 'set'
require_relative 'import_tree'
require_relative 'protected_paths'

module CopilotCheck
  # The directories a symlink at or under a .claude directory leads to in
  # the repository: Claude Code loads its settings, skills, agents and the
  # rest through the link, so whatever lies behind it is protected as the
  # path under .claude it stands for, a plan under plans/ still exempt.
  # Links on the way, and a link to a file, are protected as ImportTree
  # protects every path it reaches. Each directory is gone through once,
  # so links that lead back into it end.
  class ClaudeLinks
    SEPARATOR = '/'
    CLAUDE_DIRECTORY = ProtectedPaths.key(ProtectedPaths::CLAUDE_DIRECTORY).first

    # Each directory reached so far, by its path, with the path under a
    # .claude directory it stands for.
    attr_reader :directories

    # +tree+ is the ImportTree of +entries+; +user_directory+ where the
    # user directory is in the repository (ProtectedPaths), or nil.
    def initialize(tree, entries, user_directory:)
      @tree = tree
      @entries = entries
      @user_directory = user_directory
      @directories = {}
      @visited = Set.new
    end

    def follow
      @entries.each do |entry|
        claude_path = claude_path(entry['path'])
        visit(entry['path'], claude_path, 0) if claude_path && SkillSupport::TreeEntry.link?(entry)
      end
      @directories
    end

    private

    def visit(path, claude_path, links)
      return if links >= ImportTree::MAX_LINKS

      @tree.directories(path).each do |directory|
        next unless @visited.add?(ProtectedPaths.key(directory['path']))

        @directories[directory['path']] = claude_path
        links_below(directory['path'], claude_path).each { |link, below| visit(link, below, links + 1) }
      end
    end

    # Each link below +directory+, by its path and the path under .claude
    # it stands for, +directory+ standing for +claude_path+.
    def links_below(directory, claude_path)
      depth = directory.split(SEPARATOR).length
      @tree.below(directory).select { |below| SkillSupport::TreeEntry.link?(below) }.map do |link|
        [link['path'], [claude_path, *link['path'].split(SEPARATOR).drop(depth)].join(SEPARATOR)]
      end
    end

    # +path+ as Claude Code may load it, as it is or from the user
    # directory, where that is at or under a .claude directory; else nil.
    def claude_path(path)
      [path, ProtectedPaths.in_user_directory(path, @user_directory)].compact.find do |each|
        ProtectedPaths.key(each).include?(CLAUDE_DIRECTORY)
      end
    end
  end
end
