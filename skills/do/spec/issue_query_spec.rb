# frozen_string_literal: true

require_relative '../lib/do/issue_query'
require_relative 'support/issue_responses'

RSpec.describe Do::IssueQuery do
  include Do::Testing::IssueResponses

  subject(:query) { described_class.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner)) }

  def fetch(repository = recorded_repository, number = 24)
    query.fetch(repository, number)
  end

  it 'sends the query and variables the fixtures were recorded with' do
    { 'issue-24' => 24, 'pull-request-25' => 25, 'missing-issue' => 99_999 }.each do |name, number|
      expect(JSON.parse(fixture("graphql/#{name}.request.json")))
        .to eq(JSON.parse(issue_request(recorded_repository, number))), name
    end
  end

  it 'reads the recorded issue, its ledger comment and its repository' do
    expect_issue_query(fixture('graphql/issue-24.json'))
    result = fetch

    expect([result.kind, result.viewer, result.repository_id, result.default_branch_ref])
      .to eq([:issue, 'sgbett', 'R_kgDOQzoXSg', 'master'])
    expect(result.repository.to_h).to eq(name_with_owner: recorded_repository, owner: 'sgbett', visibility: 'PUBLIC')
    expect(result.issue.author.to_h).to eq(login: 'sgbett', association: 'OWNER', viewer_did_author: true)
    expect(result.issue.edits.to_h).to eq(logins: ['sgbett'] * 7, complete: true)
    expect([result.comments.map(&:database_id), result.comments_complete])
      .to eq([[6_867_069_660, 6_881_236_280], true])
    expect(result.labels.map(&:name)).to include('project:hlr', 'discovery')
    expect(result.issue.labels).to eq(['project:hlr'])
    expect([result.open_blockers, result.blockers]).to eq([0, []])
    expect([result.parent, result.ancestors, result.sub_issues, result.branches, result.project_items])
      .to eq([nil, [], [], [], 0])
  end

  it 'tells a pull request number, as recorded' do
    expect_issue_query(fixture('graphql/pull-request-25.json'), number: 25)

    expect(fetch(recorded_repository, 25).kind).to eq(:pull_request)
  end

  it 'tells a number that names nothing, as recorded, from a repository that is not there' do
    expect_issue_query(fixture('graphql/missing-issue.json'), number: 99_999, exit_status: 1,
                                                              stderr: fixture('graphql/missing-issue.stderr'))
    missing_repository = { 'data' => { 'viewer' => { 'login' => 'sgbett' }, 'repository' => nil },
                           'errors' => [{ 'type' => 'NOT_FOUND', 'path' => ['repository'], 'message' => 'Not here' }] }
    expect_issue_query(missing_repository, repository: 'example-owner/nothing', number: 1, exit_status: 1)

    expect([fetch(recorded_repository, 99_999).kind, fetch('example-owner/nothing', 1).kind])
      .to eq(%i[missing_issue missing_repository])
  end

  it 'raises any other GraphQL error, a NOT_FOUND elsewhere included' do
    [[{ 'type' => 'FORBIDDEN', 'path' => ['repository'], 'message' => 'Forbidden' }],
     [{ 'type' => 'NOT_FOUND', 'path' => %w[repository issueOrPullRequest parent], 'message' => 'Gone' }],
     [{ 'type' => 'NOT_FOUND', 'path' => ['repository'], 'message' => 'Gone' },
      { 'type' => 'RATE_LIMITED', 'message' => 'Slow down' }]].each do |errors|
      expect_issue_query(issue_response.merge('errors' => errors), exit_status: 1)

      expect { fetch }.to raise_error(SkillSupport::GraphqlError), errors.inspect
    end
  end

  it 'tells an issue that now lives in another repository' do
    expect_issue_query(issue_response { |issue| issue['repository']['nameWithOwner'] = 'example-owner/new-home' })

    expect(fetch.kind).to eq(:moved)
  end

  it 'raises IncompleteResults when the sub-issues, branches or their pull requests overflow a page' do
    branch = { 'name' => 'feat/24-x', 'associatedPullRequests' => connection([], more: true) }
    [->(issue, _data) { issue['subIssues']['pageInfo']['hasNextPage'] = true },
     ->(_issue, data) { data['repository']['refs'] = connection([], more: true) },
     ->(_issue, data) { data['repository']['refs'] = connection([branch]) }].each do |change|
      expect_issue_query(issue_response(&change))

      expect { fetch }.to raise_error(SkillSupport::IncompleteResults)
    end
  end

  it "records the repository's labels cut off at a page, keeping the page, as they decide nothing" do
    expect_issue_query(fixture('graphql/issue-24.json'))
    expect_issue_query(issue_response { |_issue, data| data['repository']['labels']['pageInfo']['hasNextPage'] = true })

    expect([fetch, fetch].map { |result| [result.labels.length, result.labels_complete] })
      .to eq([[11, true], [11, false]])
  end

  it "raises IncompleteResults when the issue's own labels overflow a page, as one could be discovery" do
    expect_issue_query(issue_response { |issue| issue['labels']['pageInfo']['hasNextPage'] = true })

    expect { fetch }.to raise_error(SkillSupport::IncompleteResults)
  end

  it "reads the parent's labels, and raises IncompleteResults when they overflow a page" do
    parent = issue_node(20, recorded_repository, labels: %w[project:hlr discovery])
    cut_off = issue_node(20, recorded_repository).merge('labels' => connection([], more: true))
    expect_issue_query(issue_response)
    expect_issue_query(issue_response { |issue| issue['parent'] = parent })
    expect_issue_query(issue_response { |issue| issue['parent'] = cut_off })

    expect([fetch.parent, fetch.parent.labels]).to eq([nil, %w[project:hlr discovery]])
    expect { fetch }.to raise_error(SkillSupport::IncompleteResults)
  end

  describe 'the issues above the parent' do
    let(:parent) { issue_node(20, recorded_repository) }

    # Fetches the recorded issue beneath its parent and +ancestors+.
    def fetch_beneath(*ancestors)
      expect_issue_query(issue_response { |issue| issue['parent'] = beneath(parent, *ancestors) })
      fetch
    end

    def chain(length)
      (1..length).map { |number| ancestor_node(number) }
    end

    it 'reads each, nearest first, by its number, repository and label names' do
      result = fetch_beneath(ancestor_node(10, labels: %w[project:hlr discovery]),
                             ancestor_node(5, 'example-owner/hidden', visibility: 'PRIVATE'))

      expect(result.parent.number).to eq(20)
      expect(result.ancestors.map { |ancestor| [ancestor.number, ancestor.labels] })
        .to eq([[10, %w[project:hlr discovery]], [5, []]])
      expect(result.ancestors.last.repository.to_h)
        .to eq(name_with_owner: 'example-owner/hidden', owner: 'example-owner', visibility: 'PRIVATE')
    end

    it 'reads none above a parent at the top, and seven above it, as deep as GitHub nests, asking for as many' do
      expect([0, 7].map { |length| fetch_beneath(*chain(length)).ancestors.map(&:number) }).to eq([[], [*1..7]])
      expect(described_class::QUERY.scan('...ancestor').length).to eq(Do::AncestorMapping::LEVELS)
    end

    it 'raises IncompleteResults when the last one read still has a parent, as one further up could be discovery' do
      expect { fetch_beneath(*chain(7), { 'id' => 'I_example8' }) }
        .to raise_error(SkillSupport::IncompleteResults, /more issues are above the issue than are read/)
    end

    it "raises IncompleteResults when one's labels overflow a page, as one could be discovery" do
      cut_off = ancestor_node(10).merge('labels' => connection([], more: true))

      expect { fetch_beneath(ancestor_node(11), cut_off) }.to raise_error(SkillSupport::IncompleteResults, /labels/)
    end

    it 'raises UnexpectedResponse on one without its number or a named repository, never passing over it' do
      [{ 'number' => nil }, { 'repository' => nil }, { 'repository' => { 'nameWithOwner' => nil } }].each do |partial|
        expect { fetch_beneath(ancestor_node(10).merge(partial)) }
          .to raise_error(SkillSupport::UnexpectedResponse), partial.inspect
      end
    end
  end

  it 'raises UnexpectedResponse on a label with no name, or a null one, on the issue, a relative or the repository' do
    holders = { issue: ->(issue, _data, node) { issue['labels'] = node['labels'] },
                parent: ->(issue, _data, node) { issue['parent'] = node },
                ancestor: lambda do |issue, _data, node|
                  issue['parent'] = beneath(issue_node(20, recorded_repository), node)
                end,
                sub_issue: ->(issue, _data, node) { issue['subIssues'] = connection([node]) },
                repository: ->(_issue, data, node) { data['repository']['labels'] = node['labels'] } }

    holders.to_a.product([{ 'name' => nil }, nil]).each do |(holder, change), label|
      node = issue_node(31, recorded_repository).merge('labels' => connection([{ 'name' => 'project:hlr' }, label]))
      expect_issue_query(issue_response { |issue, data| change.call(issue, data, node) })

      expect { fetch }.to raise_error(SkillSupport::UnexpectedResponse, /a label without a name/), holder.to_s
    end
  end

  it "reads each sub-issue's label names and open blockers, raised to the open ones it lists" do
    nodes = [blocked_node(31, open: 1, states: ['CLOSED'], labels: %w[discovery x]),
             blocked_node(32, states: %w[OPEN OPEN CLOSED])]
    expect_issue_query(issue_response { |issue| issue['subIssues'] = connection(nodes) })

    expect(fetch.sub_issues.map { |sub_issue| sub_issue.to_h.values_at(:labels, :open_blockers) })
      .to eq([[%w[discovery x], 1], [[], 2]])
  end

  it "raises IncompleteResults when a sub-issue's labels overflow a page, and UnexpectedResponse without its count" do
    cut_off = issue_node(31, recorded_repository).merge('labels' => connection([], more: true))
    uncounted = issue_node(31, recorded_repository).except('issueDependenciesSummary')
    expect_issue_query(issue_response { |issue| issue['subIssues'] = connection([cut_off]) })
    expect_issue_query(issue_response { |issue| issue['subIssues'] = connection([uncounted]) })

    expect { fetch }.to raise_error(SkillSupport::IncompleteResults)
    expect { fetch }.to raise_error(SkillSupport::UnexpectedResponse)
  end

  it "counts each sub-issue's own open sub-issues, a null one or one without a state among them" do
    nodes = [with_own_sub_issues(blocked_node(31), ['OPEN', 'CLOSED', nil]),
             with_own_sub_issues(blocked_node(32), ['CLOSED']), blocked_node(33)]
    nodes.first['subIssues']['nodes'] << {}
    expect_issue_query(issue_response { |issue| issue['subIssues'] = connection(nodes) })

    expect(fetch.sub_issues.map(&:open_sub_issues)).to eq([3, 0, 0])
  end

  it "raises IncompleteResults when a sub-issue's own sub-issues overflow a page, as one could be open" do
    cut_off = with_own_sub_issues(blocked_node(31), ['CLOSED'], more: true)
    expect_issue_query(issue_response { |issue| issue['subIssues'] = connection([cut_off]) })

    expect { fetch }.to raise_error(SkillSupport::IncompleteResults)
  end

  it "counts an open blocker it lists but can't name, should GitHub's count leave it out" do
    expect_issue_query(issue_response { |issue| block!(issue, 0, [blocker_node(6).merge('repository' => nil)]) })
    result = fetch

    expect([result.open_blockers, result.blockers]).to eq([1, []])
  end

  it "reads the issue's blockers, skipping any node it can't read, as the count decides" do
    expect_issue_query(issue_response do |issue|
      block!(issue, 2, [nil, { 'number' => 5 }, blocker_node(6, 'example-owner/not a name'),
                        blocker_node(8, 'example-owner/hidden', visibility: 'PRIVATE')])
    end)
    result = fetch

    expect([result.open_blockers, result.blockers.map { |blocker| [blocker.number, blocker.state] }])
      .to eq([2, [[8, 'OPEN']]])
    expect(result.blockers.first.repository.to_h)
      .to eq(name_with_owner: 'example-owner/hidden', owner: 'example-owner', visibility: 'PRIVATE')
  end

  it 'raises UnexpectedResponse without the count of open blockers, which GitHub always gives' do
    expect_issue_query(issue_response { |issue| issue.delete('issueDependenciesSummary') })

    expect { fetch }.to raise_error(SkillSupport::UnexpectedResponse)
  end

  it 'records cut-off comments, editors and renamers for its caller to fail closed on' do
    expect_issue_query(issue_response do |issue|
      issue['comments']['pageInfo']['hasNextPage'] = true
      issue['parent'] = issue_node(3, 'example-owner/upstream', by: authored_by('example-author'))
                        .merge('userContentEdits' => editors(['example-author', nil]),
                               'timelineItems' => connection([], more: true))
    end)
    result = fetch

    expect(result.comments_complete).to be(false)
    expect(result.parent.edits.to_h).to eq(logins: ['example-author', nil], complete: false)
  end

  it 'collects whoever renamed an issue beside whoever edited its body' do
    expect_issue_query(issue_response do |issue|
      issue['parent'] = issue_node(3, 'example-owner/upstream', by: authored_by('example-author'))
                        .merge('timelineItems' => connection([{ 'actor' => { 'login' => 'example-stranger' } }]))
    end)

    expect(fetch.parent.edits.to_h).to eq(logins: %w[example-author example-stranger], complete: true)
  end

  it 'reads a deleted author as a nil login' do
    expect_issue_query(issue_response { |issue| issue['author'] = nil })

    expect(fetch.issue.author.login).to be_nil
  end

  it 'keeps only feat/<N>-* branches, whose pull requests go into this repository' do
    pull_requests = [{ 'number' => 30, 'author' => { 'login' => 'sgbett' }, 'authorAssociation' => 'OWNER',
                       'viewerDidAuthor' => true, 'baseRepository' => { 'nameWithOwner' => 'SGBETT/dotfiles-claude' } },
                     { 'number' => 4, 'author' => { 'login' => 'sgbett' }, 'authorAssociation' => 'NONE',
                       'viewerDidAuthor' => true, 'baseRepository' => { 'nameWithOwner' => 'example-owner/upstream' } }]
    refs = [{ 'name' => 'feat/24-work', 'associatedPullRequests' => connection(pull_requests) },
            { 'name' => 'old/feat/24-work', 'associatedPullRequests' => connection([]) }]
    expect_issue_query(issue_response { |_issue, data| data['repository']['refs'] = connection(refs) })

    expect(fetch.branches.map { |branch| [branch.name, branch.pull_requests.map(&:number)] })
      .to eq([['feat/24-work', [30]]])
  end

  describe '#branch_names' do
    it "lists the issue's feat/<N>-* branches, though GitHub matches the name anywhere" do
      expect_branches_query(20, %w[feat/20-parent-work feat/200-other old/feat/20-parent-work])

      expect(query.branch_names(recorded_repository, 20)).to eq(['feat/20-parent-work'])
    end

    it 'raises IncompleteResults when they overflow a page' do
      expect_branches_query(20, ['feat/20-a'], more: true)

      expect { query.branch_names(recorded_repository, 20) }.to raise_error(SkillSupport::IncompleteResults)
    end
  end
end
