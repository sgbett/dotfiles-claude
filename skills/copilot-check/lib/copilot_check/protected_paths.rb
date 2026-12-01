# frozen_string_literal: true

module CopilotCheck
  # Which of a pull request's paths change what GitHub Actions runs, what
  # Claude Code loads from a checkout, or the instructions Copilot reviews
  # with: its rubric, its path-specific instructions, its agent skills
  # (under .github/skills/, .agents/skills/ or .claude/skills/) and the
  # other files it takes instructions from. Copilot reads them from the
  # head, so a pull request that changes them steers its own review and,
  # once merged, every later one, as the rubric's "## Do not flag" list
  # filters out findings from them all.
  class ProtectedPaths
    WORKFLOW_DIRECTORIES = %w[.github/workflows/ .github/actions/].freeze
    RUBRIC = '.github/copilot-instructions.md'
    # Copilot code review's path-specific instructions, *.instructions.md.
    INSTRUCTIONS_DIRECTORY = '.github/instructions/'
    # Where GitHub says a project keeps the agent skills Copilot code review
    # reads, each a directory holding a SKILL.md, besides .claude/skills/,
    # which CLAUDE_DIRECTORY covers.
    SKILLS_DIRECTORIES = %w[.github/skills/ .agents/skills/].freeze
    # What Claude Code loads from a checkout: its rules, local rules and
    # project MCP servers. Copilot code review reads CLAUDE.md too.
    CLAUDE_FILES = %w[CLAUDE.md CLAUDE.local.md .mcp.json].freeze
    # The other files Copilot code review takes instructions from.
    COPILOT_FILES = %w[AGENTS.md GEMINI.md REVIEW.md].freeze
    CLAUDE_DIRECTORY = '.claude'
    PLANS_DIRECTORY = 'plans'
    # Segments git never records in a path, and that could make one resolve
    # elsewhere than it reads.
    UNRESOLVED_SEGMENTS = ['', '.', '..'].freeze
    # HFS+ ignores default-ignorable code points in a name, so .claude with
    # U+200C inside it opens as .claude. Removing them all, not only those
    # HFS+ ignores, can only protect more.
    IGNORABLE = /\p{Default_Ignorable_Code_Point}/
    # NTFS drops a name's trailing dots and spaces, so CLAUDE.md. opens as
    # CLAUDE.md.
    TRAILING_DOTS_AND_SPACES = /[. ]+\z/
    PROTECTED_DIRECTORIES = [*WORKFLOW_DIRECTORIES, INSTRUCTIONS_DIRECTORY, *SKILLS_DIRECTORIES].freeze
    PROTECTED_NAMES = [*CLAUDE_FILES, *COPILOT_FILES].freeze

    # +segment+ as some file system may open it: without default-ignorable
    # code points or trailing dots and spaces.
    def self.normalise(segment)
      segment.gsub(IGNORABLE, '').sub(TRAILING_DOTS_AND_SPACES, '')
    end

    # +path+'s segments as some file system may open them, composed (NFC),
    # as HFS+ decomposes a name, and case folded, so that two paths one
    # opens as the same file compare equal.
    def self.key(path)
      path.split('/', -1).map { |segment| normalise(segment).unicode_normalize(:nfc).downcase(:fold) }
    end

    # +path+ as Claude Code loads it from its user directory, which is
    # +user_directory+ in the repository ('' for its root, nil for none):
    # .claude/<rest> for a path under it, and .claude itself for the
    # directory or one above it, as a file or link put in its place moves
    # it; else nil.
    def self.in_user_directory(path, user_directory)
      return if user_directory.nil?
      return "#{CLAUDE_DIRECTORY}/#{path}" if user_directory.empty?

      prefix = key(user_directory)
      segments = path.split('/', -1)
      shared = [segments.length, prefix.length].min
      return unless key(segments.first(shared).join('/')) == prefix.first(shared)

      [CLAUDE_DIRECTORY, *segments.drop(prefix.length)].join('/')
    end

    # +user_directory+ is where Claude Code's user directory is in the
    # repository (UserDirectory), '' for the root of a worktree, or nil
    # when it isn't in one: Claude Code loads it as a .claude directory, so
    # its skills/, rules/, settings.json and the rest steer every session.
    # +imported+ are the paths the base's instruction files import
    # (ImportWalk), each protected with every directory above it, as a
    # file or link put in a directory's place changes what the import
    # reaches. +linked+ maps each directory a link at or under a .claude
    # directory leads to (ClaudeLinks) to the path under .claude it stands
    # for, so that a path under it is protected as that path would be.
    def initialize(user_directory: nil, imported: [], linked: {})
      @user_directory = user_directory
      @imported = imported.map { |path| self.class.key(path) }
      @linked = linked.map { |directory, claude_path| [self.class.key(directory), claude_path] }
    end

    attr_reader :user_directory

    # This policy with +paths+ imported, and +linked+ directories, too.
    def with_imports(paths, linked = {})
      self.class.new(user_directory: @user_directory, imported: paths, linked: linked)
    end

    def select(paths)
      paths.select { |path| protected?(path) }
    end

    # Whether +path+ is, or is under, .github/workflows/, .github/actions/,
    # .github/instructions/, .github/skills/ or .agents/skills/, is
    # .github/copilot-instructions.md, is a file named CLAUDE.md,
    # CLAUDE.local.md, .mcp.json, AGENTS.md, GEMINI.md or REVIEW.md, or is,
    # or is under, a .claude directory other than as a plan in its plans/,
    # those last two at any depth, as Claude Code can start in any directory
    # of a checkout and GitHub doesn't say where Copilot looks for each; or,
    # under the user directory, would be any of these as .claude/<the rest>;
    # or is an imported path or a directory above one; or, under a linked
    # directory, would be protected as the path it stands for.
    # Claude Code doesn't load a plan as configuration: an agent reads one
    # once it is merged or when asked to, so a plan nothing imports doesn't
    # steer the pull request's own promotion (#33). A pull request's files
    # are never directories, so one at a directory's own path is a symlink
    # or submodule in its place. Each segment is compared as some file
    # system may open it, so that a path one opens as a protected path is
    # held: case is ignored, and default-ignorable code points and trailing
    # dots and spaces are removed. 8.3 short names such as CLAUDE~1.MD aren't
    # covered: whether a volume has them, and what each is, depends on the
    # volume.
    def protected?(path)
      loaded = self.class.in_user_directory(path, @user_directory)
      listed?(path) || (!loaded.nil? && listed?(loaded)) || imported?(path) || linked?(path)
    end

    private

    def linked?(path)
      changed = self.class.key(path)
      segments = path.split('/', -1)
      @linked.any? do |directory, claude_path|
        changed.first(directory.length) == directory &&
          listed?([claude_path, *segments.drop(directory.length)].join('/'))
      end
    end

    def imported?(path)
      changed = self.class.key(path)
      @imported.any? { |imported| imported.first(changed.length) == changed }
    end

    def listed?(path)
      parts = path.split('/', -1)
      normalised = parts.map { |part| self.class.normalise(part) }
      joined = normalised.join('/')
      name = File.basename(joined)
      PROTECTED_DIRECTORIES.any? { |directory| "#{joined.downcase}/".start_with?(directory) } ||
        joined.casecmp?(RUBRIC) || PROTECTED_NAMES.any? { |protected_name| name.casecmp?(protected_name) } ||
        under_claude_directory?(parts, normalised)
    end

    # Whether some segment of +normalised+, the normalised +parts+, is
    # .claude and isn't followed by a plans segment with more after it. The
    # exemption takes the .claude and plans segments as they are in +parts+,
    # so a segment that only normalises to either is held, the safe side, as
    # only some file systems open it as that directory. A path with
    # a segment that is, or normalises to, empty, . or .. gets no exemption,
    # as it may resolve to something other than a plan.
    # Warning: an import into plans/, or a symlink an import, a rules file,
    # a rules directory or a .claude directory goes through, is protected
    # (ImportWalk), but the exemption still assumes nothing else that Claude
    # Code loads or runs reaches into it: any other symlink, such as
    # .claude/skills/x -> ../plans/x; a hook, statusLine or MCP server
    # command in the settings or .mcp.json that runs a script under
    # .claude/plans/; or an instruction file the base doesn't hold, whose
    # imports are never read, such as an untracked CLAUDE.local.md, the
    # user directory's own files where it isn't this repository, or a
    # CLAUDE.md above the checkout. Any of these would load or run a plan
    # the pull request changes.
    def under_claude_directory?(parts, normalised)
      exemptible = ![*parts, *normalised].intersect?(UNRESOLVED_SEGMENTS)
      normalised.each_index.any? do |index|
        normalised[index].casecmp?(CLAUDE_DIRECTORY) && !(exemptible && plan_below?(parts, index))
      end
    end

    def plan_below?(parts, index)
      parts.length > index + 2 && parts[index].casecmp?(CLAUDE_DIRECTORY) &&
        parts[index + 1].casecmp?(PLANS_DIRECTORY)
    end
  end
end
