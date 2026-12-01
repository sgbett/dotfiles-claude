# frozen_string_literal: true

require_relative 'focus_sections'
require_relative 'rules_sources'

module SkillSupport
  # A repository's security focus: every "## Security focus" section of its
  # rules sources (RulesSources), as they stand at one commit.
  class SecurityFocus
    # +sources+ are the paths the sections came from, in the rules sources'
    # order; +text+ is every section, in that order.
    Result = Struct.new(:sources, :text, keyword_init: true) do
      def found?
        !sources.empty?
      end
    end

    # The Result for +documents+, RulesSources' Documents, for a caller that
    # has read them already.
    def self.of(documents)
      sources = []
      sections = []
      documents.each do |document|
        found = FocusSections.extract(document.text)
        next if found.empty?

        sources << document.path
        sections.concat(found)
      end
      Result.new(sources: sources, text: sections.join("\n\n"))
    end

    # +files+ is the RepositoryFiles to read through, which fixes the host.
    def initialize(files)
      @files = files
    end

    # The Result for +repository+ at +ref+, a commit.
    def read(repository, ref)
      self.class.of(RulesSources.new(@files).read(repository, ref))
    end
  end
end
