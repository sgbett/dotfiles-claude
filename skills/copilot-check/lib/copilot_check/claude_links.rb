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
  # protects every path it reaches. A directory two links lead to stands
  # for the path outside plans/ where one does, so that the exemption
  # never decides for it; each is gone through at most twice, once for
  # each, so links that lead back into it end.
  class ClaudeLinks
    SEPARATOR = '/'
    CLAUDE_DIRECTORY = ProtectedPaths.key(ProtectedPaths::CLAUDE_DIRECTORY).first
    PLANS = [CLAUDE_DIRECTORY, ProtectedPaths::PLANS_DIRECTORY].freeze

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

      plan = plan?(claude_path)
      @tree.directories(path).each do |directory|
        next unless first_visit?(directory['path'], plan)

        @directories[directory['path']] = claude_path
        links_below(directory['path'], claude_path).each { |link, below| visit(link, below, links + 1) }
      end
    end

    # Whether +directory+ is yet to be gone through as standing for a path
    # under plans/, or not, as +plan+ says; one already standing for a
    # path outside plans/ keeps it.
    def first_visit?(directory, plan)
      @visited.add?([ProtectedPaths.key(directory), plan]) && !(plan && @directories.key?(directory))
    end

    # Each link below +directory+, by its path and the path under .claude
    # it stands for, +directory+ standing for +claude_path+.
    def links_below(directory, claude_path)
      depth = directory.split(SEPARATOR).length
      @tree.below(directory).select { |below| SkillSupport::TreeEntry.link?(below) }.map do |link|
        [link['path'], [claude_path, *link['path'].split(SEPARATOR).drop(depth)].join(SEPARATOR)]
      end
    end

    def plan?(claude_path)
      ProtectedPaths.key(claude_path).each_cons(PLANS.length).include?(PLANS)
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
