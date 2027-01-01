# frozen_string_literal: true

require_relative 'issue_reference'
require_relative 'reasons'

module Do
  # Where the issue /do was given lives, for pre-flight and record alike: its
  # host and repository, with a bare number naming an issue in the repository
  # origin resolves to (SkillSupport::RepositoryLocator).
  class IssueLocator
    def initialize(runner)
      @locator = SkillSupport::RepositoryLocator.new(runner, reasons: Reasons)
    end

    # Yields the issue's IssueReference::Reference, its host and repository
    # resolved, and returns what the block returns; or returns the stop or
    # ask that comes first: +argument+ isn't an issue reference, is a bare
    # number with no origin to resolve it through, or names a host gh isn't
    # logged in to.
    def locate(argument, &)
      reference = IssueReference.parse(argument)
      return Reasons.not_an_issue(:not_a_reference) unless reference
      return through_origin(reference.number, &) if reference.bare?

      @locator.on_logged_in_host(reference.host) { yield reference }
    end

    private

    def through_origin(number)
      @locator.through_origin do |host, repository|
        yield IssueReference::Reference.new(host: host, repository: repository, number: number)
      end
    end
  end
end
