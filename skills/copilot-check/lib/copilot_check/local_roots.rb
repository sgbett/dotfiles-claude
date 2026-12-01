# frozen_string_literal: true

require_relative 'protected_paths'
require_relative 'worktrees'

module CopilotCheck
  # Where the repository sits on this machine: each of its worktrees, as
  # written and with symlinks resolved. An absolute path names a file of
  # the repository only under one of these, as written or with symlinks on
  # this machine resolved, as they are for the user directory (~/.claude)
  # where it is a link into a worktree. All of it is machine-local, so none
  # of it reaches output or a failure's message.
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

    # +path+'s segments with empty and . ones dropped and each .. taking
    # the one before it, as written, never through the file system; and
    # whether a .. went above the first.
    def self.segments(path)
      escaped = false
      segments = path.split(SEPARATOR).each_with_object([]) do |segment, kept|
        next if segment.empty? || segment == CURRENT

        if segment != PARENT
          kept.push(segment)
        elsif kept.pop.nil?
          escaped = true
        end
      end
      [segments, escaped]
    end

    # +path+, an absolute path, with its segments resolved as written; a ..
    # above the root stays at the root.
    def self.lexical(path)
      "#{SEPARATOR}#{segments(path).first.join(SEPARATOR)}"
    end

    # +checkout+ is the run's checkout.
    def initialize(runner, checkout:)
      @runner = runner
      @checkout = checkout
    end

    # The repository paths +absolute+, an absolute path, names under any
    # root, as written and with symlinks on this machine resolved: '' for
    # a root itself, and none for a path outside every root.
    def repository_paths(absolute)
      written = self.class.lexical(absolute)
      [written, resolved(written)].compact.uniq.flat_map { |path| roots.filter_map { |root| below(root, path) } }.uniq
    end

    # Each way +absolute+, an absolute path as a link gives it, goes into
    # a root: the segments after a start of it that names one, as written
    # or with symlinks on this machine resolved, its .. segments not yet
    # resolved, as a link inside the repository may come before one. A
    # rest that starts with .. leaves the root it starts from, and a longer
    # start that names a root, if any, gives the way it goes back in.
    def within(absolute)
      parts = absolute.split(SEPARATOR).reject(&:empty?)
      (0..parts.length).filter_map do |length|
        start = self.class.lexical("#{SEPARATOR}#{parts.first(length).join(SEPARATOR)}")
        rest = parts.drop(length)
        rest if rest.first != PARENT && [start, resolved(start)].compact.any? { |path| root?(path) }
      end.uniq
    end

    # Each way +relative+, a path from the repository's root that leaves
    # it through "..", goes back into a root, from each root, as #within
    # gives them.
    def back_in(relative)
      roots.flat_map { |root| within("#{root}#{SEPARATOR}#{relative}") }.uniq
    end

    # The repository paths +relative+, a path from the repository's root
    # that leaves it through "..", names from each root.
    def outside(relative)
      roots.flat_map { |root| repository_paths("#{root}#{SEPARATOR}#{relative}") }.uniq
    end

    private

    def roots
      @roots ||= worktrees.flat_map { |root| [self.class.lexical(root), resolved(root)] }.compact.uniq
    end

    def worktrees
      Worktrees.new(@runner, directory: @checkout).paths
    rescue SkillSupport::GitError
      raise Unreadable
    end

    def root?(path)
      roots.any? { |root| key(segments(root)) == key(segments(path)) }
    end

    # +path+ at or below +root+, or nil.
    def below(root, path)
      root_segments = segments(root)
      path_segments = segments(path)
      return unless path_segments.length >= root_segments.length &&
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
