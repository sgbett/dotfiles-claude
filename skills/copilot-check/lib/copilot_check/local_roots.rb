# frozen_string_literal: true

require_relative 'protected_paths'
require_relative 'worktrees'

module CopilotCheck
  # Where the repository sits on this machine: each of its worktrees and,
  # where it is a worktree of the repository (UserDirectory), Claude Code's
  # user directory, each as written and with symlinks resolved. An absolute
  # path names a file of the repository only under one of these. All of it
  # is machine-local, so none of it reaches output or a failure's message.
  class LocalRoots
    # git failed to list the worktrees.
    class Unreadable < SkillSupport::Error
      def initialize
        super("git could not list the worktrees of the checkout's repository")
      end
    end

    SEPARATOR = '/'
    CURRENT = '.'
    PARENT = '..'

    # +path+, an absolute path, with its empty, . and .. segments resolved
    # as written, never through the file system.
    def self.lexical(path)
      segments = path.split(SEPARATOR).each_with_object([]) do |segment, kept|
        next if segment.empty? || segment == CURRENT

        segment == PARENT ? kept.pop : kept.push(segment)
      end
      "#{SEPARATOR}#{segments.join(SEPARATOR)}"
    end

    # +checkout+ is the run's checkout; +user_directory+ the user
    # directory's path where it is a worktree of the repository, else nil.
    def initialize(runner, checkout:, user_directory: nil)
      @runner = runner
      @checkout = checkout
      @user_directory = user_directory
    end

    # The repository paths +absolute+, an absolute path, names under any
    # root, as written and with symlinks on this machine resolved; none for
    # a path outside every root or at one's top level.
    def repository_paths(absolute)
      written = self.class.lexical(absolute)
      [written, resolved(written)].compact.uniq.flat_map { |path| roots.filter_map { |root| below(root, path) } }.uniq
    end

    # The repository paths +relative+, a path from the repository's root
    # that leaves it through "..", names from each root.
    def outside(relative)
      roots.flat_map { |root| repository_paths("#{root}#{SEPARATOR}#{relative}") }.uniq
    end

    private

    def roots
      @roots ||= [*worktrees, *@user_directory].flat_map { |root| [self.class.lexical(root), resolved(root)] }
                                               .compact.uniq
    end

    def worktrees
      Worktrees.new(@runner, directory: @checkout).paths
    rescue SkillSupport::GitError
      raise Unreadable
    end

    # +path+ below +root+, or nil.
    def below(root, path)
      root_segments = segments(root)
      path_segments = segments(path)
      return unless path_segments.length > root_segments.length &&
                    key(path_segments.first(root_segments.length)) == key(root_segments)

      path_segments.drop(root_segments.length).join(SEPARATOR)
    end

    def segments(path)
      path.split(SEPARATOR).reject(&:empty?)
    end

    # Compared as ProtectedPaths compares paths, as a file system may open
    # them.
    def key(segments)
      ProtectedPaths.key(segments.join(SEPARATOR))
    end

    # +path+ with symlinks resolved as far as it exists on this machine, or
    # nil when that can't be read.
    def resolved(path)
      existing = path
      missing = []
      until File.exist?(existing)
        return if existing == SEPARATOR

        missing.unshift(File.basename(existing))
        existing = File.dirname(existing)
      end
      File.join(File.realpath(existing), *missing)
    rescue SystemCallError, ArgumentError, EncodingError
      nil
    end
  end
end
