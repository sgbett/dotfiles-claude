# frozen_string_literal: true

module CopilotCheck
  # What setup reads from the base branch, which the pull request can't
  # change: the rubric, .github/copilot-instructions.md, where only a 404
  # means there is none; and the rules sources (SkillSupport::RulesSources),
  # with their security focus (SkillSupport::SecurityFocus), which the
  # security gate reviews Copilot's fixes against.
  class BaseFiles
    RUBRIC = '.github/copilot-instructions.md'

    # +rubric+ is the rubric's text, nil when there is none; +rules_sources+
    # the paths of the rules sources; +focus+ the SecurityFocus::Result.
    attr_reader :rubric, :rules_sources, :focus

    # The BaseFiles of +repository+ ("owner/repo") at +base+, read through
    # +github+, the Gh for its host.
    def self.read(github, repository, base)
      files = SkillSupport::RepositoryFiles.new(github)
      rubric = files.read(repository, RUBRIC, ref: base)
      raise SkillSupport::UnexpectedResponse, "#{RUBRIC} is a directory, not a file" if rubric.is_a?(Array)

      rules = SkillSupport::RulesSources.new(files).read(repository, base)
      new(rubric, rules.map(&:path), SkillSupport::SecurityFocus.of(rules))
    end

    def initialize(rubric, rules_sources, focus)
      @rubric = rubric
      @rules_sources = rules_sources
      @focus = focus
    end
  end
end
