# frozen_string_literal: true

require_relative 'user_skills'

module RepoConsistency
  # Where, as paths of a repository's tree, Claude Code finds the
  # instructions it loads into every session (SkillSupport::InstructionFiles)
  # and the skills and commands the repository ships. Instruction files are
  # matched ignoring case, as a case-insensitive file system loads claude.md
  # or .Claude/rules/x.MD all the same; a shipping path is exact, since a
  # skill's name is its directory's.
  module SkillPaths
    CLAUDE_DIRECTORY = '.claude'
    PROJECT_MEMORY = SkillSupport::InstructionFiles::PROJECT_MEMORY.map(&:downcase).freeze
    AGENTS_FALLBACK = SkillSupport::InstructionFiles::AGENTS_FALLBACK.map(&:downcase).freeze
    AGENTS_FALLBACK_UNLESS = SkillSupport::InstructionFiles::AGENTS_FALLBACK_UNLESS.map(&:downcase).freeze
    # Every file whose presence decides what Claude Code loads.
    WATCHED_FILES = (AGENTS_FALLBACK_UNLESS + AGENTS_FALLBACK).freeze
    RULES = "#{SkillSupport::InstructionFiles::RULES_DIRECTORY.downcase}/".freeze
    SKILLS = '.claude/skills/'
    COMMANDS = '.claude/commands/'
    MARKDOWN = '.md'
    SKILL_FILE = 'SKILL.md'
    # A link in place of one of these directories leaves the tree silent on
    # everything a checkout would find inside it.
    DIRECTORIES = %w[.claude .claude/rules .claude/skills .claude/commands].freeze

    module_function

    # Whether +path+, an entry of the root tree, is the .claude directory.
    def claude_directory?(path)
      path.casecmp?(CLAUDE_DIRECTORY)
    end

    # Those of +paths+, a repository's files, that Claude Code loads as
    # instructions: the project memory, else the AGENTS.md fallback, and
    # the rules. A CLAUDE.local.md switches the fallback off but is never
    # one of them: it is a person's own, so no source of a repository's
    # instructions, as SkillSupport::RulesSources has it.
    def instruction_paths(paths)
      loaded = named(paths, PROJECT_MEMORY)
      loaded += named(paths, AGENTS_FALLBACK) if named(paths, AGENTS_FALLBACK_UNLESS).empty?
      loaded + paths.select { |path| rule?(path) }
    end

    def named(paths, names)
      paths.select { |path| names.include?(path.downcase) }
    end

    def rule?(path)
      path.downcase.start_with?(RULES) && SkillSupport::InstructionFiles.rule?(path)
    end

    # The file that ships +name+ as a skill: a skill directory without one
    # is no skill to Claude Code.
    def skill_file(name)
      "#{SKILLS}#{name}/#{SKILL_FILE}"
    end

    # The file that ships +name+ as a command, a colon standing for a
    # directory.
    def command_file(name)
      "#{COMMANDS}#{name.tr(':', '/')}#{MARKDOWN}"
    end

    def shipping_files(name)
      [skill_file(name), command_file(name)]
    end

    # Whether a symlink, or with +submodule+ a submodule, at +path+ would
    # hide from the tree an instruction file, a skill or command the
    # repository ships, or a directory holding them. A symlink named as a
    # Markdown file stands for a file, which the contents API reads through
    # when its target is in the repository; any other could stand for a
    # directory, a link's name not saying which. A submodule is always one.
    def hides_from_tree?(path, submodule:)
      watched?(path) && (submodule || !path.downcase.end_with?(MARKDOWN))
    end

    # Anything under rules/ or commands/ could be one of those. Under
    # skills/, only an entry named as a user-level skill could hide one the
    # repository ships; a repository's own linked skill hides nothing.
    def watched?(path)
      folded = path.downcase
      WATCHED_FILES.include?(folded) || DIRECTORIES.include?(folded) || folded.start_with?(RULES, COMMANDS) ||
        (folded.start_with?(SKILLS) && UserSkills::NAMES.include?(path[SKILLS.length..]))
    end

    private_class_method :named, :rule?, :watched?
  end
end
