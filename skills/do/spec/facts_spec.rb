# frozen_string_literal: true

require_relative '../lib/do/facts'
require_relative 'support/issue_responses'

RSpec.describe Do::Facts do
  include Do::Testing::IssueResponses

  let(:branch) { 'feat/24-hlr-do-and-copilot-check-move' }
  let(:gate_path) { File.join(sandbox.work_directory, '.git', 'do', 'I_kwDOQzoXSs8AAAABfBUanQ-gate.md') }
  let(:title) { JSON.parse(fixture('graphql/issue-24.json')).dig('data', 'repository', 'issueOrPullRequest', 'title') }

  def run(reference = 'sgbett/dotfiles-claude#24')
    outcome = described_class.new(reference, runner: fake_runner).call
    [outcome.exit_code, JSON.parse(outcome.to_json)]
  end

  # The local calls that follow the query: the gate file's directory, then
  # the default branch.
  def expect_local_calls
    fake_runner.expect_call(%w[git rev-parse --path-format=absolute --git-common-dir],
                            stdout: "#{sandbox.work_directory}/.git\n")
    fake_runner.expect_call(['git', 'check-ref-format', '--branch', branch], stdout: "#{branch}\n")
  end

  # The issue body's read, which follows them when it holds the acceptance
  # criteria: by default #24's, as recorded.
  def expect_issue_body(body = nil, host: 'github.com', repository: recorded_repository)
    stdout = body ? JSON.generate('body' => body) : fixture('rest/issue-24.json')
    fake_runner.expect_call(['gh', 'api', '--hostname', host, '-X', 'GET', "repos/#{repository}/issues/24"],
                            stdout: stdout)
  end

  # +body+ is false when the criteria live in the ledger, so no body is read.
  def facts(response = issue_response, reference: 'sgbett/dotfiles-claude#24', body: nil)
    expect_gh_login
    expect_issue_query(response)
    expect_local_calls
    expect_issue_body(body) unless body == false
    run(reference)
  end

  def untrusted!(node)
    node.merge!('author' => { 'login' => 'example-stranger' }, 'authorAssociation' => 'NONE',
                'viewerDidAuthor' => false)
  end

  def write_gate_file(text)
    FileUtils.mkdir_p(File.dirname(gate_path))
    File.write(gate_path, text)
  end

  # Every string in +output+ with the keys that lead to it.
  def texts(value, path = [])
    case value
    when Hash then value.flat_map { |key, child| texts(child, path + [key]) }
    when Array then value.flat_map { |child| texts(child, path) }
    when String then [[path, value]]
    else []
    end
  end

  describe 'the recorded issue' do
    it 'proceeds with its facts, status first and the fields in the order the lead reads them' do
      exit_code, output = facts(fixture('graphql/issue-24.json'))

      expect([exit_code, output.keys])
        .to eq([0, %w[status reference summary repository issue parent discovery_above sub_issues blocked_by ledger
                      ignored_markers gate branches parent_branches slug default_branch read session_only]])
      expect(output['reference']).to eq('sgbett/dotfiles-claude#24')
      expect(output['summary']).to eq('issue' => 'sgbett/dotfiles-claude#24', 'untrusted_authors' => [],
                                      'parent' => nil, 'resume_point' => nil, 'open_gate_findings' => [],
                                      'ambiguous_boxes' => [], 'ignored_markers' => [], 'skipped_sub_issues' => [],
                                      'waiting_sub_issues' => [])
      expect(output['issue']).to include('number' => 24, 'discovery' => false, 'author' => 'sgbett', 'trusted' => true,
                                         'trust_reason' => 'viewer', 'github_text' => { 'title' => title })
      expect(output.values_at('slug', 'default_branch', 'read'))
        .to eq(['hlr-do-and-copilot-check-move', branch, ['references/resume.md']])
      expect(output['blocked_by']).to eq('open' => 0, 'issues' => [])
      expect(output['session_only'])
        .to eq('gate_file' => gate_path, 'not_nameable' => [], 'discovery_above' => nil, 'blocked_by' => [],
               'unusable_branches' => [])
      expect(output['repository'].values_at('default_branch_ref', 'labels_truncated')).to eq(['master', false])
    end

    it 'finds the ledger with items L1 to L11, all built, and no gate lines' do
      _exit_code, output = facts(fixture('graphql/issue-24.json'))

      expect(output['ledger']).to include('comment_id' => 6_867_069_660, 'author' => 'sgbett', 'gates' => [],
                                          'first_unbuilt' => nil, 'adopted_criteria' => false)
      expect(output['ledger']['items'].map { |item| item.values_at('id', 'kind', 'checked') })
        .to eq((1..11).map { |n| ["L#{n}", 'item', true] })
    end

    it 'prints no body, and GitHub text only under github_text' do
      _exit_code, output = facts(fixture('graphql/issue-24.json'))

      expect(JSON.generate(output)).not_to include('<!-- do:breakdown -->', 'Shared decisions')
      expect(texts(output).select { |_path, text| text == title }.map(&:first))
        .to eq([%w[issue github_text title]])
      expect(texts(output).reject { |path, _text| path.include?('github_text') }.map(&:last)).to all(be_ascii_only)
    end

    it 'reads the issue the same from a URL, giving owner/repo#N for every later call' do
      _exit_code, output = facts(reference: 'https://github.com/sgbett/dotfiles-claude/issues/24')

      expect(output.values_at('reference', 'summary'))
        .to match(['sgbett/dotfiles-claude#24', include('issue' => 'sgbett/dotfiles-claude#24')])
    end

    it 'gives the reference in the name GitHub gives the repository, whatever case the user wrote' do
      expect_gh_login
      expect_issue_query(issue_response, repository: 'SGBETT/Dotfiles-Claude')
      expect_local_calls
      expect_issue_body

      expect(run('SGBETT/Dotfiles-Claude#24').last['reference']).to eq('sgbett/dotfiles-claude#24')
    end

    it "goes on with the repository's first 100 labels when there are more, saying so, as they decide nothing" do
      _exit_code, output = facts(issue_response do |_issue, data|
        data['repository']['labels']['pageInfo']['hasNextPage'] = true
      end)

      expect([output['status'], output['repository']['labels'].length, output['repository']['labels_truncated']])
        .to eq(['proceed', 11, true])
    end
  end

  describe "the issue body's boxes" do
    it 'lists each by position, ticked or not, with the start of its text as a label under github_text' do
      _exit_code, output = facts

      boxes = output['issue']['boxes']
      expect(boxes.map { |box| box.values_at('position', 'checked') }).to eq((1..11).map { |n| [n, false] })
      expect(boxes.first['github_text']['label'])
        .to eq('**Pre-flight is a tested script.** `skills/do/bin/preflight…')
      expect(boxes.map { |box| box['github_text']['label'].length }.max).to eq(60)
    end

    it 'gives the digest of the boxes it counted, as closes and tick work it out to check against' do
      body = JSON.parse(fixture('rest/issue-24.json'))['body']
      _exit_code, output = facts

      expect(output['issue'].values_at('boxes_ambiguous', 'boxes_digest'))
        .to eq([false, Do::Checklist.scan(body, target: :issue_body).digest])
    end

    it 'counts them as GitHub renders them: any marker, nested ones included, those in comments left out' do
      body = "Intro\n1. [ ] One\n   - [x] a detail\n2. [X] Two\n\n<!--\n- [ ] Not rendered\n-->\n> * [ ] Three\n"
      _exit_code, output = facts(body: body)

      expect(output['issue']['boxes'].map { |box| [box['position'], box['checked'], box['github_text']['label']] })
        .to eq([[1, false, 'One'], [2, true, 'a detail'], [3, true, 'Two'], [4, false, 'Three']])
    end

    it 'lists none, reading no body, when the acceptance criteria live in the ledger' do
      response = issue_response do |issue|
        untrusted!(issue)
        issue['comments']['nodes'][0]['body'] += "\n### Adopted acceptance criteria\n- the confirmed criteria\n"
      end

      expect(facts(response, body: false).last['issue'].values_at('boxes', 'boxes_ambiguous', 'boxes_digest'))
        .to eq([nil, nil, nil])
    end

    it 'goes on when a line of the body or the ledger reads like a box it cannot place, saying where' do
      body_output = facts(body: "- [ ] One\n[ ] Two, with no list marker\n").last
      ledger_output = facts(issue_response do |issue|
        issue['comments']['nodes'][0]['body'] = "<!-- do:breakdown -->\n- [ ] **L1 One.**\n-  [ ]x **L2**\n"
      end).last

      expect([body_output, ledger_output].map { |output| output['status'] }).to eq(%w[proceed proceed])
      expect(body_output['issue'].values_at('boxes_ambiguous', 'boxes')).to match([true, [include('position' => 1)]])
      expect(ledger_output['ledger'].values_at('boxes_ambiguous', 'first_unbuilt')).to eq([true, 'L1'])
      expect([body_output, ledger_output].map { |output| output['summary']['ambiguous_boxes'] })
        .to eq([['issue body, lines 2: boxes /do cannot place, which hold the issue open in record closes and ' \
                 'stop record tick'],
                ['ledger, lines 3: boxes /do cannot place, which hold the issue open in record closes and stop ' \
                 'record tick']])
    end
  end

  describe 'another host' do
    it "gives the issue's URL as the reference every later call takes" do
      ghe = 'example-owner/example-repo'
      response = issue_response do |issue, data|
        [data['repository'], issue['repository']].each do |node|
          node.merge!('nameWithOwner' => ghe, 'owner' => { 'login' => 'example-owner' })
        end
      end
      expect_gh_login('ghe.example.com')
      fake_runner.expect_call(%w[gh api graphql --hostname ghe.example.com --input -], stdin: issue_request(ghe, 24),
                                                                                       stdout: JSON.generate(response))
      expect_local_calls
      expect_issue_body("- [ ] One\n", host: 'ghe.example.com', repository: ghe)

      expect(run("https://ghe.example.com/#{ghe}/issues/24").last['reference'])
        .to eq("https://ghe.example.com/#{ghe}/issues/24")
    end
  end

  describe 'a host gh is not logged in to' do
    it 'stops before any request to it, given in a URL' do
      expect_gh_login('ghe.example.com', logged_in: false)

      expect(run('https://ghe.example.com/example-owner/example-repo/issues/7'))
        .to eq([2, { 'status' => 'stop', 'reason' => 'host_not_logged_in',
                     'message' => Do::Reasons::MESSAGES[:host_not_logged_in], 'host' => 'ghe.example.com' }])
    end
  end

  describe 'a bare number' do
    let(:origin) { 'https://github.com/sgbett/dotfiles-claude.git' }

    def expect_origin(url, exit_status: 0)
      fake_runner.expect_call(%w[git remote get-url origin], stdout: url ? "#{url}\n" : '', exit_status: exit_status,
                                                             stderr: url ? '' : "error: No such remote 'origin'\n")
    end

    it 'names an issue in the repository origin resolves to, as gh resolves it, which every later call names' do
      expect_origin(origin)
      expect_gh_login
      fake_runner.expect_call(['gh', 'repo', 'view', origin, '--json', 'nameWithOwner,url'],
                              stdout: fixture('repo-view/origin.json'))
      expect_issue_query(issue_response)
      expect_local_calls
      expect_issue_body
      output = run('24').last

      expect(output.values_at('reference', 'summary'))
        .to match(['sgbett/dotfiles-claude#24', include('issue' => 'sgbett/dotfiles-claude#24')])
    end

    it "queries the host gh resolves origin's repository on, once gh is logged in to it" do
      ghe = 'https://ghe.example.com/example-owner/example-repo.git'
      expect_origin(ghe)
      expect_gh_login('ghe.example.com')
      fake_runner.expect_call(['gh', 'repo', 'view', ghe, '--json', 'nameWithOwner,url'],
                              stdout: '{"nameWithOwner":"example-owner/example-repo",' \
                                      '"url":"https://ghe.example.com/example-owner/example-repo"}')
      fake_runner.expect_call(%w[gh api graphql --hostname ghe.example.com --input -],
                              stdin: issue_request('example-owner/example-repo', 24),
                              stdout: JSON.generate(issue_response do |_issue, data|
                                data['repository']['issueOrPullRequest'] = { '__typename' => 'PullRequest' }
                              end))

      expect(run('24')).to eq([2, { 'status' => 'stop', 'reason' => 'not_an_issue',
                                    'message' => Do::Reasons::NOT_AN_ISSUE_MESSAGES[:pull_request] }])
    end

    it 'asks for the repository when there is no origin, or one without a URL' do
      ask = { 'reason' => 'no_origin', 'message' => Do::Reasons::MESSAGES[:no_origin] }

      [nil, '/srv/git/example-repo.git'].each do |url|
        expect_origin(url, exit_status: url ? 0 : 2)

        expect(run('24')).to eq([3, { 'status' => 'ask', 'asks' => [ask] }]), url.inspect
      end
    end
  end

  describe 'what is not an issue' do
    it 'stops on anything but an issue reference, before any call' do
      %w[garbage -24 example-owner/example-repo https://github.com/sgbett/dotfiles-claude/pull/25].each do |reference|
        expect(run(reference))
          .to eq([2, { 'status' => 'stop', 'reason' => 'not_an_issue',
                       'message' => Do::Reasons::NOT_AN_ISSUE_MESSAGES[:not_a_reference] }]), reference
      end
    end

    it 'stops on a pull request number, a number that names nothing, and an issue that has moved' do
      expect_gh_login
      expect_issue_query(fixture('graphql/pull-request-25.json'), number: 25)
      expect_gh_login
      expect_issue_query(fixture('graphql/missing-issue.json'), number: 99_999, exit_status: 1,
                                                                stderr: fixture('graphql/missing-issue.stderr'))
      expect_gh_login
      expect_issue_query(issue_response { |issue| issue['repository']['nameWithOwner'] = 'example-owner/new-home' })

      %w[sgbett/dotfiles-claude#25 sgbett/dotfiles-claude#99999 sgbett/dotfiles-claude#24].zip(
        %i[pull_request missing_issue moved]
      ).each do |reference, why|
        expect(run(reference)).to eq([2, { 'status' => 'stop', 'reason' => 'not_an_issue',
                                           'message' => Do::Reasons::NOT_AN_ISSUE_MESSAGES.fetch(why) }])
      end
    end
  end

  describe 'trust' do
    it "asks for the criteria to adopt when the issue's author isn't trusted, with the facts beside it" do
      exit_code, output = facts(issue_response { |issue| untrusted!(issue) }, body: false)

      expect([exit_code, output['status'], output['asks']])
        .to eq([3, 'ask', [{ 'reason' => 'untrusted_author_criteria',
                             'message' => Do::Reasons::MESSAGES[:untrusted_author_criteria],
                             'authors' => ['issue'] }]])
      expect(output['issue']).to include('trusted' => false, 'trust_reason' => 'untrusted_association')
      expect(output['summary']['untrusted_authors']).to eq(['issue by example-stranger'])
    end

    it 'goes on once the ledger records the adopted criteria' do
      response = issue_response do |issue|
        untrusted!(issue)
        issue['comments']['nodes'][0]['body'] += "\n### Adopted acceptance criteria\n- the confirmed criteria\n"
      end

      expect(facts(response, body: false).first).to eq(0)
    end

    it "asks when a parent elsewhere isn't trusted, and points to other-repositories.md" do
      exit_code, output = facts(issue_response do |issue|
        issue['parent'] = issue_node(3, 'example-owner/upstream', by: authored_by('example-author'))
      end, body: false)

      expect([exit_code, output['asks'].map { |ask| ask['authors'] }]).to eq([3, [['parent']]])
      expect(output['parent']).to include('reference' => 'example-owner/upstream#3', 'same_repository' => false,
                                          'nameable' => true, 'trusted' => false, 'trust_reason' => 'different_owner')
      expect(output['read']).to eq(%w[references/resume.md references/other-repositories.md])
    end

    it "doesn't trust a parent elsewhere that someone other than its author renamed, the viewer's included" do
      _exit_code, output = facts(issue_response do |issue|
        issue['parent'] = issue_node(3, 'example-owner/upstream')
                          .merge('timelineItems' => connection([{ 'actor' => { 'login' => 'example-stranger' } }]))
      end, body: false)

      expect(output['parent']).to include('trusted' => false, 'trust_reason' => 'edited_by_others')
      expect(output['asks'].map { |ask| ask['authors'] }).to eq([['parent']])
    end

    it 'ignores, and lists, an earlier breakdown marker by an untrusted author' do
      planted = comment_node("<!-- do:breakdown -->\n- [ ] **L1 Planted.**",
                             database_id: 7, by: authored_by('example-stranger', association: 'CONTRIBUTOR'))
      _exit_code, output = facts(issue_response { |issue| issue['comments']['nodes'].unshift(planted) })

      expect(output['ledger']['comment_id']).to eq(6_867_069_660)
      expect(output['ignored_markers'])
        .to eq([{ 'comment_id' => 7, 'author' => 'example-stranger', 'trust_reason' => 'untrusted_association' }])
      expect(output['summary']['ignored_markers']).to eq(['example-stranger (comment 7)'])
    end

    it 'flags the trust of each pull request open on a branch in flight' do
      pull_requests = [{ 'number' => 31, **authored_by('example-stranger', association: 'NONE'),
                         'baseRepository' => { 'nameWithOwner' => recorded_repository } }]
      _exit_code, output = facts(issue_response do |_issue, data|
        data['repository']['refs'] = connection([{ 'name' => 'feat/24-work',
                                                   'associatedPullRequests' => connection(pull_requests) }])
      end)

      expect(output['branches']).to eq([{ 'name' => 'feat/24-work', 'pull_requests' => [
                                         { 'number' => 31, 'author' => 'example-stranger', 'trusted' => false,
                                           'trust_reason' => 'untrusted_association' }
                                       ] }])
    end
  end

  describe 'comments beyond the first page' do
    let(:planted) do
      comment_node('<!-- do:breakdown -->', database_id: 7, by: authored_by('example-stranger', association: 'NONE'))
    end

    it 'asks when none of the first 100 is a trusted ledger, which may be on a later page' do
      exit_code, output = facts(issue_response do |issue|
        issue['comments'] = connection([planted], more: true)
      end)

      expect([exit_code, output['asks'].map { |ask| ask['reason'] }, output['ledger']])
        .to eq([3, ['comments_truncated'], nil])
    end

    it 'goes on when a trusted ledger is among them, being the earliest there is' do
      expect(facts(issue_response { |issue| issue['comments']['pageInfo']['hasNextPage'] = true }).first).to eq(0)
    end
  end

  describe 'the security gate' do
    it 'stops on an open finding answered advisory, never printing its text' do
      write_gate_file("## G1: open\nAnswer: advisory\n\nThe unfixed flaw in detail.\n")
      exit_code, output = facts

      expect([exit_code, output['status'], output['reason']]).to eq([2, 'stop', 'gate_advisory'])
      expect(output['gate']).to eq('open' => ['G1'], 'partial' => ['G1'], 'missing' => [], 'advisory' => ['G1'])
      expect(output['read']).to include('references/gate-block.md')
      expect(JSON.generate(output)).not_to include('unfixed flaw')
    end

    it 'asks when the ledger has an open gate line the gate file lacks' do
      exit_code, output = facts(issue_response do |issue|
        issue['comments']['nodes'][0]['body'] += "\nGate G2: open\n"
      end)

      expect([exit_code, output['asks']])
        .to eq([3, [{ 'reason' => 'gate_record_missing', 'message' => Do::Reasons::MESSAGES[:gate_record_missing],
                      'findings' => ['G2'] }]])
      expect([output['summary']['open_gate_findings'], output['read']])
        .to eq([['G2'], %w[references/resume.md references/gate-block.md]])
    end

    it 'lists an open finding the ledger has no line for as left part-way, and goes on' do
      write_gate_file("## G1: open\nAnswer: fix here\n\nA flaw.\n")
      exit_code, output = facts

      expect([exit_code, output['gate']['partial'], output['read']])
        .to eq([0, ['G1'], %w[references/resume.md references/gate-block.md]])
    end
  end

  describe 'a discovery issue' do
    def labelled(*names, &block)
      issue_response do |issue, data|
        issue['labels'] = connection(names.map { |name| { 'name' => name } })
        block&.call(issue, data)
      end
    end

    it 'stops, whatever case the label is in, with its facts beside the constant message' do
      %w[discovery Discovery DISCOVERY].each do |name|
        exit_code, output = facts(labelled('project:hlr', name))

        expect([exit_code, output.values_at('status', 'reason', 'message')])
          .to eq([2, ['stop', 'discovery', Do::Reasons::MESSAGES[:discovery]]]), name
        expect(output['issue']['discovery']).to be(true), name
      end
    end

    it 'stops a resumed run, with a trusted ledger, and a fresh one alike' do
      fresh = labelled('discovery') { |issue| issue['comments'] = connection([]) }

      expect([facts(labelled('discovery')), facts(fresh)].map { |_exit_code, output| output['reason'] })
        .to eq(%w[discovery discovery])
    end

    it 'goes on for a label that only contains the word' do
      expect(facts(labelled('discovery-done', 'not discovery')).last.values_at('status', 'issue'))
        .to match(['proceed', include('discovery' => false)])
    end

    it 'stops on an advisory gate finding first, as its "Push nothing" must not hide behind this stop' do
      write_gate_file("## G1: open\nAnswer: advisory\n\nA flaw.\n")

      expect(facts(labelled('discovery')).last.values_at('reason', 'issue'))
        .to match(['gate_advisory', include('discovery' => true)])
    end

    def under(parent_labels, *own_labels, above: [], state: 'OPEN')
      labelled(*own_labels) do |issue|
        parent = issue_node(3, 'example-owner/upstream', labels: parent_labels).merge('state' => state)
        issue['parent'] = beneath(parent, *above)
      end
    end

    # Runs facts on +response+, which fails before any call after the query.
    def failing_facts(response)
      expect_gh_login
      expect_issue_query(response)
      run
    end

    it 'stops on a parent labelled discovery, as a sub-issue made before the question reopened has no label' do
      %w[OPEN CLOSED].each do |state|
        exit_code, output = facts(under(%w[project:hlr Discovery], state: state))

        expect([exit_code, output.values_at('status', 'reason', 'message', 'discovery_above')])
          .to eq([2, ['stop', 'parent_discovery', Do::Reasons::MESSAGES[:parent_discovery],
                      'example-owner/upstream#3']])
        expect([output['issue']['discovery'], output['parent']['discovery']]).to eq([false, true])
      end
    end

    it "stops the same on a grandparent, naming it, parent.discovery staying the parent's own" do
      exit_code, output = facts(under([], above: [ancestor_node(2, labels: ['discovery'])]))

      expect([exit_code, output.values_at('status', 'reason', 'message', 'discovery_above')])
        .to eq([2, ['stop', 'parent_discovery', Do::Reasons::MESSAGES[:parent_discovery], '#2']])
      expect([output['parent']['discovery'], output['session_only']['discovery_above']]).to eq([false, nil])
    end

    it 'stops on one at the last level GitHub nests to, and fails on a chain deeper than that' do
      chain = [*(11..16).map { |number| ancestor_node(number) }, ancestor_node(17, labels: ['discovery'])]

      expect(facts(under([], above: chain)).last.values_at('reason', 'discovery_above')).to eq(%w[parent_discovery #17])
      expect { failing_facts(under([], above: [*chain, { 'id' => 'I_example18' }])) }
        .to raise_error(SkillSupport::IncompleteResults)
    end

    it 'names the nearest of several' do
      above = [ancestor_node(12), ancestor_node(11, 'example-owner/public-repo', labels: ['discovery']),
               ancestor_node(10, labels: ['discovery'])]

      expect(facts(under([], above: above)).last['discovery_above']).to eq('example-owner/public-repo#11')
    end

    it 'names one in a repository that may not be named only in session_only, above the parent or the parent itself' do
      hidden = ancestor_node(8, 'example-owner/hidden', visibility: 'PRIVATE', labels: ['discovery'])
      parent = issue_node(8, 'example-owner/hidden', visibility: 'PRIVATE', labels: ['discovery'])

      [under([], above: [hidden]), labelled { |issue| issue['parent'] = parent }].each do |response|
        exit_code, output = facts(response)

        expect([exit_code, output.values_at('reason', 'discovery_above'), output['session_only']['discovery_above']])
          .to eq([2, ['parent_discovery', nil], 'example-owner/hidden#8'])
        expect(JSON.generate(output.except('session_only'))).not_to include('example-owner/hidden')
      end
    end

    it 'goes on with no discovery anywhere above, and fails when a label list that could hide one is cut off' do
      above = [ancestor_node(2, labels: ['project:hlr']), ancestor_node(1)]
      cut_off = ancestor_node(1).merge('labels' => connection([], more: true))

      expect(facts(under([], above: above)).last.values_at('status', 'discovery_above')).to eq(['proceed', nil])
      expect { failing_facts(under([], above: [above.first, cut_off])) }.to raise_error(SkillSupport::IncompleteResults)
    end

    it "stops on the issue's own label before its parent's, and goes on under a parent without one" do
      reasons = [under(['discovery'], 'discovery'), under(['project:hlr'])].map do |response|
        facts(response).last.values_at('status', 'reason')
      end

      expect(reasons).to eq([%w[stop discovery], ['proceed', nil]])
    end
  end

  describe 'a blocked issue' do
    def blocked(open, nodes, &block)
      issue_response do |issue, data|
        block!(issue, open, nodes)
        block&.call(issue, data)
      end
    end

    def stop_reason(response)
      facts(response).last.values_at('status', 'reason')
    end

    it 'stops on an open blocker, naming it by reference and state, with no title, beside the constant message' do
      exit_code, output = facts(blocked(1, [blocker_node(30)]))

      expect([exit_code, output.values_at('status', 'reason', 'message')])
        .to eq([2, ['stop', 'blocked', Do::Reasons::MESSAGES[:blocked]]])
      expect(output['blocked_by']).to eq('open' => 1, 'issues' => [{ 'reference' => '#30', 'state' => 'OPEN' }])
    end

    it "stops on GitHub's count alone, for a blocker the viewer can't see or past the first page" do
      expect(stop_reason(blocked(1, []))).to eq(%w[stop blocked])
    end

    it 'stops on an open blocker in the list though the count says none' do
      expect(stop_reason(blocked(0, [blocker_node(30)]))).to eq(%w[stop blocked])
    end

    it "stops on an open blocker in the list that it can't name, naming none" do
      exit_code, output = facts(blocked(0, [blocker_node(30).merge('repository' => nil)]))

      expect([exit_code, output['reason'], output['blocked_by']]).to eq([2, 'blocked', { 'open' => 1, 'issues' => [] }])
      expect(output['session_only']['blocked_by']).to eq([])
    end

    it 'goes on when every blocker is closed, still listing them' do
      _exit_code, output = facts(blocked(0, [blocker_node(30, state: 'CLOSED')]))

      expect(output.values_at('status', 'blocked_by'))
        .to eq(['proceed', { 'open' => 0, 'issues' => [{ 'reference' => '#30', 'state' => 'CLOSED' }] }])
    end

    it 'skips a null or partial blocker, never failing, and still stops on the count' do
      partial = [nil, { 'number' => 5 }, { 'number' => 6, 'state' => 'OPEN', 'repository' => nil },
                 { 'number' => 7, 'state' => 'OPEN', 'repository' => { 'nameWithOwner' => 'example-owner/x' } },
                 blocker_node(30)]
      exit_code, output = facts(blocked(1, partial))

      expect([exit_code, output['reason'], output['blocked_by']['issues'].map { |issue| issue['reference'] }])
        .to eq([2, 'blocked', ['#30']])
    end

    it 'names a blocker here or in a public repository, and leaves one that may not be named to session_only' do
      nodes = [blocker_node(30), blocker_node(5, 'example-owner/public-repo'),
               blocker_node(8, 'example-owner/hidden', visibility: 'PRIVATE')]
      _exit_code, output = facts(blocked(3, nodes))

      expect(output['blocked_by']['issues'].map { |issue| issue['reference'] })
        .to eq(['#30', 'example-owner/public-repo#5'])
      expect(output['session_only']['blocked_by'])
        .to eq([{ 'reference' => 'example-owner/hidden#8', 'state' => 'OPEN' }])
      expect(JSON.generate(output.except('session_only'))).not_to include('example-owner/hidden')
    end

    it 'stops on an advisory gate finding first, and on discovery before a blocker, the blockers listed either way' do
      write_gate_file("## G1: open\nAnswer: advisory\n\nA flaw.\n")
      advisory = facts(blocked(1, [blocker_node(30)])).last
      FileUtils.rm(gate_path)
      discovery = facts(blocked(1, [blocker_node(30)]) do |issue|
        issue['labels'] = connection([{ 'name' => 'discovery' }])
      end).last

      expect([advisory, discovery].map { |output| [output['reason'], output['blocked_by']['open']] })
        .to eq([['gate_advisory', 1], ['discovery', 1]])
    end
  end

  describe 'the parent and sub-issues' do
    it 'lists the branches of a parent in this repository, the default base' do
      expect_gh_login
      expect_issue_query(issue_response { |issue| issue['parent'] = issue_node(20, recorded_repository) })
      expect_branches_query(20, %w[feat/20-parent old/feat/20-parent])
      expect_local_calls
      expect_issue_body
      output = run.last

      expect([output['parent_branches'], output['summary']['parent']]).to eq([['feat/20-parent'], '#20'])
    end

    it 'reads ledger lines for sub-issues here and elsewhere, resuming from the first this run builds' do
      _exit_code, output = facts(issue_response do |issue|
        issue['subIssues'] = connection([issue_node(31, recorded_repository), issue_node(5, 'example-owner/upstream')])
        issue['comments']['nodes'][0]['body'] =
          "<!-- do:breakdown -->\n- [x] **L1 Done.**\n- [ ] example-owner/upstream#5 Theirs\n- [ ] #31 Ours\n"
      end)

      expect(output['ledger']['items'].map { |item| item.values_at('id', 'kind', 'checked', 'state') })
        .to eq([['L1', 'item', true, nil], ['example-owner/upstream#5', 'sub_issue_elsewhere', false, 'OPEN'],
                ['#31', 'sub_issue', false, 'OPEN']])
      expect([output['ledger']['first_unbuilt'], output['summary']['resume_point']]).to eq(['#31', '#31'])
    end

    it 'keeps an issue in a repository that may not be named out of everything but session_only' do
      hidden = issue_node(8, 'example-owner/hidden', visibility: 'PRIVATE')
      _exit_code, output = facts(issue_response { |issue| issue['subIssues'] = connection([hidden]) })

      expect(output['sub_issues']).to eq([{ 'id' => 'I_example8', 'reference' => nil, 'same_repository' => false,
                                            'nameable' => false, 'state' => 'OPEN', 'author' => 'sgbett',
                                            'trusted' => true, 'trust_reason' => 'viewer', 'waiting' => [] }])
      expect(output['session_only']['not_nameable'])
        .to eq([{ 'id' => 'I_example8', 'reference' => 'example-owner/hidden#8',
                  'github_text' => { 'title' => 'Example issue 8' } }])
      expect(JSON.generate(output.except('session_only'))).not_to include('example-owner/hidden', 'Example issue 8')
      expect(output['summary']['skipped_sub_issues']).to eq(["an issue in a repository that isn't public"])
    end

    it "keeps a branch name holding a character no script takes, the default's, this issue's or the parent's, " \
       'to session_only' do
      odd = "feat/24-x';y"
      expect_gh_login
      expect_issue_query(issue_response do |issue, data|
        issue['parent'] = issue_node(20, recorded_repository)
        data['repository']['defaultBranchRef'] = { 'name' => 'main$(x)' }
        data['repository']['refs'] = connection([odd, 'feat/24-work'].map do |name|
          { 'name' => name, 'associatedPullRequests' => connection([]) }
        end)
      end)
      expect_branches_query(20, ['feat/20-parent', 'feat/20-$(y)'])
      expect_local_calls
      expect_issue_body
      output = run.last

      expect(output.values_at('branches', 'parent_branches'))
        .to eq([[{ 'name' => 'feat/24-work', 'pull_requests' => [] }], ['feat/20-parent']])
      expect(output['repository']['default_branch_ref']).to be_nil
      expect(output['session_only']['unusable_branches']).to eq(['main$(x)', odd, 'feat/20-$(y)'])
      expect(JSON.generate(output.except('session_only'))).not_to include("x';y", '$(x)', '$(y)')
    end

    it 'skips, and names, a linked sub-issue by an untrusted author' do
      stranger = issue_node(9, recorded_repository, by: authored_by('example-stranger', association: 'NONE'))
      _exit_code, output = facts(issue_response { |issue| issue['subIssues'] = connection([stranger]) })

      expect(output['summary']['skipped_sub_issues']).to eq(['#9 by example-stranger (untrusted_association)'])
    end
  end

  describe 'sub-issues waiting to be built' do
    let(:nodes) do
      [blocked_node(31, labels: ['Discovery']), blocked_node(32, open: 1),
       blocked_node(33, states: ['OPEN'], labels: ['discovery']), blocked_node(34),
       blocked_node(35, labels: ['discovery'], open: 1).merge('state' => 'CLOSED'),
       blocked_node(36, labels: ['discovery'], by: authored_by('example-stranger', association: 'NONE'))
         .merge('state' => 'CLOSED'),
       blocked_node(5, 'example-owner/upstream', labels: ['discovery'], open: 1)]
    end

    # facts with +nodes+ as the sub-issues and a ledger of +ledger+.
    def waiting_facts(ledger)
      facts(issue_response do |issue|
        issue['subIssues'] = connection(nodes)
        issue['comments']['nodes'][0]['body'] = "<!-- do:breakdown -->\n#{ledger}"
      end).last
    end

    it 'names why each one here that is not settled waits on its sub_issues entry, its ledger item and in the ' \
       'summary' do
      output = waiting_facts("- [ ] #31 A\n- [ ] #32 B\n- [ ] #33 C\n- [ ] #34 D\n- [ ] #35 E\n- [ ] #36 G\n" \
                             "- [ ] example-owner/upstream#5 F\n")
      reasons = [['waiting_discovery'], ['waiting_blocked'], %w[waiting_discovery waiting_blocked], [], [],
                 ['waiting_discovery'], []]

      expect(output['status']).to eq('proceed')
      expect(output['sub_issues'].map { |sub_issue| sub_issue['waiting'] }).to eq(reasons)
      expect(output['ledger']['items'].map { |item| item['waiting'] }).to eq(reasons)
      expect(output['summary']['waiting_sub_issues'])
        .to eq(['#31 (waiting_discovery)', '#32 (waiting_blocked)', '#33 (waiting_discovery, waiting_blocked)',
                '#36 (waiting_discovery)'])
    end

    it "resumes from the first item it can build, past a waiting or closed sub-issue's, and from none when only " \
       'those are left' do
      past = waiting_facts("- [x] **L1 Done.**\n- [ ] #31 A\n- [ ] #35 E\n- [ ] #36 G\n- [ ] **L2 Next.**\n" \
                           "- [ ] #34 D\n")
      none = waiting_facts("- [x] **L1 Done.**\n- [ ] #31 A\n- [ ] #32 B\n- [x] #34 D\n- [ ] #35 E\n- [ ] #36 G\n")

      expect([past, none].map { |output| [output['ledger']['first_unbuilt'], output['summary']['resume_point']] })
        .to eq([%w[L2 L2], [nil, nil]])
    end
  end

  # The walk-throughs QA ran by hand for #21, which `facts` now decides:
  # whatever names or quotes a repository that isn't public stays under
  # session_only, while a public one is named as usual.
  describe "#21's walk-throughs" do
    def related(parent:, sub_issue:)
      facts(issue_response do |issue|
        issue['parent'] = parent
        issue['subIssues'] = connection([sub_issue])
      end).last
    end

    def outside_session_only(output)
      JSON.generate(output.except('session_only'))
    end

    it 'a private parent with a public sub-issue: the parent only in session_only, the sub-issue named' do
      output = related(parent: issue_node(3, 'example-owner/private-parent', visibility: 'PRIVATE'),
                       sub_issue: issue_node(5, 'example-owner/public-sub'))

      expect(outside_session_only(output)).not_to include('private-parent', 'Example issue 3')
      expect(output['parent']).to include('reference' => nil, 'nameable' => false)
      expect(output['sub_issues'].first)
        .to include('reference' => 'example-owner/public-sub#5', 'github_text' => { 'title' => 'Example issue 5' })
      expect(output['summary'].values_at('parent', 'skipped_sub_issues'))
        .to eq(["an issue in a repository that isn't public", []])
      expect(output['session_only']['not_nameable'].map { |record| record['reference'] })
        .to eq(['example-owner/private-parent#3'])
    end

    it 'two private repositories, the parent in one and a sub-issue in the other: neither outside session_only' do
      output = related(parent: issue_node(3, 'example-owner/private-one', visibility: 'PRIVATE'),
                       sub_issue: issue_node(5, 'example-owner/private-two', visibility: 'INTERNAL'))

      expect(outside_session_only(output)).not_to include('private-one', 'private-two', 'Example issue 3',
                                                          'Example issue 5')
      not_nameable = "an issue in a repository that isn't public"
      expect(output['summary'].values_at('parent', 'skipped_sub_issues')).to eq([not_nameable, [not_nameable]])
      expect(output['session_only']['not_nameable'].map { |record| record.values_at('reference', 'github_text') })
        .to eq([['example-owner/private-one#3', { 'title' => 'Example issue 3' }],
                ['example-owner/private-two#5', { 'title' => 'Example issue 5' }]])
      expect(output['read']).to eq(%w[references/resume.md references/other-repositories.md])
    end
  end
end
