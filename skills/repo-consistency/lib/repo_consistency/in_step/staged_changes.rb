# frozen_string_literal: true

require_relative 'hunks'
require_relative 'markers'

module RepoConsistency
  module InStep
    # What the commit being made records, read from git's index and from
    # HEAD, the commit it follows: the paths it changes, which marked files
    # hold a marker, their text, and the lines each change touches.
    #
    # Warning: every call leaves GIT_INDEX_FILE, the working directory and the
    # environment as git set them for the hook, and none reads the working
    # tree. `commit -a` and `commit -- <paths>` record a temporary index that
    # GIT_INDEX_FILE names, and partial staging leaves the files on disk
    # differing from the index, so reading anything else would judge what
    # isn't being committed.
    class StagedChanges
      # --no-optional-locks is GIT_OPTIONAL_LOCKS=0: git, mid-commit, holds
      # the index, and a read here must never try to refresh it.
      GIT = ['--no-optional-locks'].freeze
      HEAD = 'HEAD^{commit}'

      # A changed path, +old_path+ in HEAD and +new_path+ in the index; nil on
      # the side where it is absent.
      Change = Struct.new(:old_path, :new_path, keyword_init: true)

      def initialize(runner)
        @git = SkillSupport::Git.new(runner)
      end

      # HEAD, or the empty tree when this is the first commit.
      def base
        @base ||= @git.line_or_nil(*GIT, 'rev-parse', '--verify', '--quiet', HEAD) ||
                  @git.output(*GIT, 'hash-object', '-t', 'tree', '--stdin', stdin: '').strip
      end

      def changes
        fields = @git.output(*GIT, 'diff', '--cached', '--name-status', '-z', '-M', '--no-relative',
                             '--no-ext-diff', base, '--').split("\0")
        changes = []
        changes << change(fields.shift, fields) until fields.empty?
        changes
      end

      # The marked files in the index that hold the token anywhere.
      def index_holders
        @index_holders ||= holders(cached: true).select { |path| Markers.marked?(path) }
      end

      # The marked files among +paths+ that hold the token anywhere in HEAD.
      # Only they are searched, as an empty pathspec would search all of HEAD.
      def base_holders(paths)
        marked = paths.select { |path| Markers.marked?(path) }
        return [] if marked.empty?

        holders(tree: base, paths: marked).map { |entry| without_revision(entry) }
      end

      def index_text(path)
        @git.output(*GIT, 'cat-file', 'blob', ":0:#{path}")
      end

      def base_text(path)
        @git.output(*GIT, 'cat-file', 'blob', "#{base}:#{path}")
      end

      # The Hunks::Lines of +change+. With both of a rename's paths given,
      # rename detection pairs them, so a rename alone changes no line.
      def hunks(change)
        paths = [change.old_path, change.new_path].compact.uniq
        Hunks.parse(@git.output(*GIT, '--literal-pathspecs', 'diff', '--cached', '-U0', '--inter-hunk-context=0',
                                '-M', '--text', '--no-color', '--no-ext-diff', '--no-textconv', '--no-relative',
                                base, '--', *paths))
      end

      private

      # A copy is read as an added file: its source is unchanged.
      def change(status, fields)
        case status.to_s[0]
        when 'M', 'T' then one_path(fields) { |path| Change.new(old_path: path, new_path: path) }
        when 'A' then one_path(fields) { |path| Change.new(old_path: nil, new_path: path) }
        when 'D' then one_path(fields) { |path| Change.new(old_path: path, new_path: nil) }
        when 'R' then two_paths(fields) { |old, new| Change.new(old_path: old, new_path: new) }
        when 'C' then two_paths(fields) { |_source, new| Change.new(old_path: nil, new_path: new) }
        else raise UnexpectedOutput, 'git diff --name-status printed a status this hook does not read'
        end
      end

      def one_path(fields)
        path = fields.shift or raise UnexpectedOutput, 'git diff --name-status printed a status without its path'

        yield path
      end

      def two_paths(fields)
        old = fields.shift
        new = fields.shift
        raise UnexpectedOutput, 'git diff --name-status printed a rename without both paths' if old.nil? || new.nil?

        yield old, new
      end

      # git grep names a match in a tree as <tree>:<path>.
      def without_revision(entry)
        prefix = "#{base}:"
        raise UnexpectedOutput, 'git grep printed a path without its revision' unless entry.start_with?(prefix)

        entry.delete_prefix(prefix)
      end

      # git grep exits 1 for no match.
      def holders(cached: false, tree: nil, paths: [])
        arguments = ['grep', *('--cached' if cached), '-l', '-z', '--full-name', '--no-color', '-i', '-E',
                     '-e', Markers::TOKEN, *tree, '--', *paths]
        @git.run(*GIT, '--literal-pathspecs', *arguments, allowed: [0, 1]).stdout.scrub.split("\0")
      end
    end
  end
end
