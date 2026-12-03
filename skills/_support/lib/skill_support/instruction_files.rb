# frozen_string_literal: true

module SkillSupport
  # The files Claude Code loads from a project as its instructions, as
  # code.claude.com/docs/en/memory.md describes them. Paths are relative to
  # the repository's root.
  module InstructionFiles
    # in-step: instruction-files
    CLAUDE_MD = 'CLAUDE.md'
    CLAUDE_LOCAL_MD = 'CLAUDE.local.md'
    AGENTS_MD = 'AGENTS.md'
    # Every name Claude Code reads as instructions, wherever it stands.
    FILE_NAMES = [CLAUDE_MD, CLAUDE_LOCAL_MD, AGENTS_MD].freeze
    CLAUDE_DIRECTORY = '.claude'
    # Searched recursively, loading only the files that end in RULE_EXTENSION.
    RULES_DIRECTORY = "#{CLAUDE_DIRECTORY}/rules".freeze
    RULE_EXTENSION = '.md'
    PROJECT_MEMORY = [CLAUDE_MD, "#{CLAUDE_DIRECTORY}/#{CLAUDE_MD}"].freeze
    # Read only where the repository has none of AGENTS_FALLBACK_UNLESS,
    # Claude Code's default.
    AGENTS_FALLBACK = [AGENTS_MD, "#{CLAUDE_DIRECTORY}/#{AGENTS_MD}"].freeze
    AGENTS_FALLBACK_UNLESS = [*PROJECT_MEMORY, CLAUDE_LOCAL_MD].freeze
    # /in-step: instruction-files

    module_function

    # Whether Claude Code loads +path+, a file under RULES_DIRECTORY,
    # whatever the case of its extension, as a file system that ignores
    # case opens a.MD as a.md.
    def rule?(path)
      path.downcase.end_with?(RULE_EXTENSION)
    end
  end
end
