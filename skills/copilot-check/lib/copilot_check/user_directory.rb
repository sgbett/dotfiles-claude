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

    # Whether the user directory +environment+ gives is, symlinks resolved, a
    # worktree of the repository +checkout+ is a checkout of: then Claude
    # Code loads that repository's root as a .claude directory. One that
    # doesn't exist, or can't be resolved, isn't.
    def checkout_of?(environment, checkout, runner)
      directory = path(environment)
      !directory.nil? && WorktreeIdentity.new(runner).worktree_of?(directory, checkout)
    rescue SystemCallError, ArgumentError
      false
    rescue SkillSupport::GitError
      raise Unreadable
    end
  end
end
