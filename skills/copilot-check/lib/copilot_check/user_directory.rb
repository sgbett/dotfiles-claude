# frozen_string_literal: true

require_relative 'worktree_identity'

module CopilotCheck
  # Claude Code's user directory, from which it loads the user's own
  # CLAUDE.md, rules, skills, settings and the rest into every session:
  # CLAUDE_CONFIG_DIR, else .claude in the home directory. Neither it nor
  # anything under it reaches a failure's message, as it is machine-local.
  module UserDirectory
    CONFIG_DIRECTORY = 'CLAUDE_CONFIG_DIR'
    HOME = 'HOME'
    DEFAULT_NAME = '.claude'

    # git failed on the user directory other than to say it is in no
    # repository.
    class Unreadable < SkillSupport::Error
      def initialize
        super('git could not say whether the user directory is a worktree of the checkout\'s repository')
      end
    end

    module_function

    # The user directory's path as +environment+ gives it, unresolved, or
    # nil when it gives neither variable.
    def path(environment)
      configured = environment[CONFIG_DIRECTORY]
      return configured unless configured.to_s.empty?

      home = environment[HOME]
      File.join(home, DEFAULT_NAME) unless home.to_s.empty?
    end

    # Where the user directory +environment+ gives is, symlinks resolved,
    # in the repository +checkout+ is a checkout of: '' for the top level of
    # one of its worktrees, the path from that top level for a directory
    # inside one, or nil for a directory in no worktree of it, or none that
    # exists. Claude Code loads that directory as a .claude directory.
    def in_repository(environment, checkout, runner)
      directory = path(environment)
      return if directory.nil?

      real = File.realpath(directory)
      identity = WorktreeIdentity.new(runner)
      top_level, common = identity.location(real)
      inside(real, top_level) if common && common == identity.location(checkout)&.last
    rescue SystemCallError, ArgumentError
      nil
    rescue SkillSupport::GitError
      raise Unreadable
    end

    # +directory+'s path from +top_level+, '' for the top level itself.
    def inside(directory, top_level)
      directory == top_level ? '' : directory.delete_prefix("#{top_level}/")
    end

    private_class_method :inside
  end
end
