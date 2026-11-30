# frozen_string_literal: true

require_relative '../../lib/do/ci_signal'

module Do
  module Testing
    # The call CiSignal makes, expected on the fake runner. Unless a spec
    # says otherwise, it answers as this repository's master does, as
    # recorded: merged pull requests with no check on their heads.
    module CiSignalCalls
      # +response+ is gh's output, or a Hash to send as JSON; +result+ any
      # other result fields.
      def expect_ci_signal(repository: 'sgbett/dotfiles-claude', base: 'master',
                           response: fixture('graphql/ci-signal-none.json'), **result)
        fake_runner.expect_call(%w[gh api graphql --hostname github.com --input -],
                                stdin: JSON.generate('query' => Do::CiSignal::QUERY,
                                                     'variables' => Do::CiSignal.variables(repository, base)),
                                stdout: response.is_a?(String) ? response : JSON.generate(response), **result)
      end

      # An answer listing +nodes+, which ci_node builds.
      def ci_response(nodes)
        { 'data' => { 'repository' => { 'pullRequests' => { 'nodes' => nodes } } } }
      end

      # A merged pull request whose head had +checks+ checks, or no rollup
      # at all for nil.
      def ci_node(number, merged_at, checks: nil)
        rollup = checks && { 'contexts' => { 'totalCount' => checks } }
        { 'number' => number, 'mergedAt' => merged_at,
          'commits' => { 'nodes' => [{ 'commit' => { 'statusCheckRollup' => rollup } }] } }
      end
    end
  end
end
