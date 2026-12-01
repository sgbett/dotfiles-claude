# frozen_string_literal: true

module Do
  # Whether a pull request's body still asks GitHub to close an issue
  # through a closing keyword, in any of the forms GitHub links: "#N" for
  # one in the pull request's repository, "owner/repo#N", or the issue's
  # URL. It over-matches on purpose, ignoring code spans, negation and
  # GitHub's own limits, since a false match only reports an issue as still
  # closing, while a missed one would leave it to close on merge unreported.
  # https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue
  module ClosingKeywords
    KEYWORD = '\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?):?[[:space:]]*'

    module_function

    # Whether +body+ references +record+, an IssueRecord, after a closing
    # keyword; +home+ is the pull request's repository (a Repository) and
    # +host+ GitHub's.
    def reference?(body, record, home:, host:)
      pattern(record, home, host).match?(body)
    end

    def pattern(record, home, host)
      repository = Regexp.escape(record.repository.name_with_owner)
      forms = ["#{repository}##{record.number}",
               "https?://#{Regexp.escape(host)}/#{repository}/issues/#{record.number}"]
      forms << "##{record.number}" if record.repository.same_as?(home)
      Regexp.new("#{KEYWORD}(?:#{forms.join('|')})(?![0-9])", Regexp::IGNORECASE)
    end

    private_class_method :pattern
  end
end
