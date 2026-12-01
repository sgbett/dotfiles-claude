# frozen_string_literal: true

require_relative 'record_calls'

module Do
  module Testing
    # The calls `record closes` makes beyond RecordCalls', expected on the
    # fake runner: the Copilot signal and CI it reads again, and, with
    # --branch, the push remote, the pull requests open on the branch and
    # the body of the one it brings into line. Their nodes are built from the one recorded for
    # #50, through its branch, as no pull request on this repository is open
    # to record; every write is synthesised.
    module ClosesCalls
      include RecordCalls

      BRANCH = 'feat/49-hlr-do-opens-a-pr-ready'
      ORIGIN_URL = 'https://github.com/sgbett/dotfiles-claude.git'
      FORK_URL = 'https://github.com/example-fork-owner/dotfiles-claude.git'
      REPO_VIEW = %w[--json nameWithOwner,parent,viewerPermission].freeze
      CLOSING_LISTS = { closes: 'closingIssuesReferences', linked: 'userLinked' }.freeze

      def expect_review_signals(base, copilot = {}, ci_signal = {})
        expect_copilot_signal(branch: base, ref: base, **copilot)
        expect_ci_signal(base: base, **ci_signal)
      end

      def with_sub_issues(*nodes, ledger: "- [ ] **L1 One.**\n")
        record_response(ledger: ledger) { |issue| issue['subIssues'] = connection(nodes) }
      end

      # The push remote +remote+ pushing to +urls+, each resolved through gh
      # to this repository, as recorded, or to the fork FORK_URL names.
      def expect_push_remote(remote: 'origin', urls: [ORIGIN_URL])
        fake_runner.expect_call(%w[git remote], stdout: "#{remote}\n")
        fake_runner.expect_call(['git', 'remote', 'get-url', '--push', '--all', remote],
                                stdout: urls.map { |url| "#{url}\n" }.join)
        urls.each do |url|
          view = url == FORK_URL ? fork_view : fixture('repo-view/push-origin.json')
          fake_runner.expect_call(['gh', 'repo', 'view', url, *REPO_VIEW], stdout: view)
        end
      end

      # The open pull requests query for +branch+, answered with +nodes+,
      # which open_pull_request_node builds, or +response+ a whole answer.
      def expect_open_pull_requests(nodes = [], response: nil, branch: BRANCH)
        response ||= { 'data' => { 'repository' => { 'pullRequests' => connection(nodes) } } }
        request = JSON.generate('query' => Do::OpenPullRequests::QUERY,
                                'variables' => Do::OpenPullRequests.variables(recorded_repository, branch))
        fake_runner.expect_call(graphql_command, stdin: request, stdout: JSON.generate(response))
      end

      # The recorded node of #50 as an open pull request, its number and
      # base, author, head repository (+head+ nil for one GitHub no longer
      # names) and +lists+, its closing list (closes:) and the part of it
      # linked by hand (linked:), each [nameWithOwner, number] pairs,
      # changed where given.
      def open_pull_request_node(number = 50, base: 'master', by: nil, head: :recorded, **lists)
        node = recorded_pull_request_node.merge('number' => number, 'baseRefName' => base, **by.to_h)
        node['headRepository'] = head && head_node(head) unless head == :recorded
        lists.each { |list, pairs| node[CLOSING_LISTS.fetch(list)] = closing_list(pairs) }
        node
      end

      def pull_request_path(number = 50)
        "repos/#{recorded_repository}/pulls/#{number}"
      end

      private

      def recorded_pull_request_node
        JSON.parse(fixture('graphql/open-pull-requests-50.json')).dig('data', 'repository', 'pullRequests', 'nodes', 0)
      end

      def head_node(name_with_owner)
        { 'nameWithOwner' => name_with_owner }
      end

      def fork_view
        JSON.generate('nameWithOwner' => 'example-fork-owner/dotfiles-claude',
                      'parent' => { 'name' => 'dotfiles-claude', 'owner' => { 'login' => 'sgbett' } },
                      'viewerPermission' => 'WRITE')
      end

      def closing_list(pairs)
        connection(pairs.map do |repository, number|
          { 'number' => number, 'repository' => { 'nameWithOwner' => repository } }
        end)
      end
    end
  end
end
