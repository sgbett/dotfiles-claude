# frozen_string_literal: true

RSpec.describe SkillSupport::RepositoryQuery do
  subject(:query) { described_class.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner)) }

  let(:here) { 'sgbett/dotfiles-claude' }
  let(:branch) { 'feat/24-hlr-do-and-copilot-check-move' }

  def expect_query(query_text, variables, response)
    fake_runner.expect_call(%w[gh api graphql --hostname github.com --input -],
                            stdin: JSON.generate('query' => query_text, 'variables' => variables),
                            stdout: response.is_a?(String) ? response : JSON.generate(response))
  end

  def expect_base(response, base: 'master')
    expect_query(described_class::BASE_QUERY, described_class.base_variables(here, base), response)
  end

  def expect_pull_requests(response)
    expect_query(described_class::PULL_REQUESTS_QUERY, described_class.pull_request_variables(here, branch), response)
  end

  def pull_requests_response(nodes, more: false)
    { 'data' => { 'repository' => { 'pullRequests' => {
      'pageInfo' => { 'hasNextPage' => more, 'hasPreviousPage' => false }, 'nodes' => nodes
    } } } }
  end

  it 'sends the queries and variables the fixtures were recorded with' do
    { 'base-master' => [described_class::BASE_QUERY, described_class.base_variables(here, 'master')],
      'base-missing' => [described_class::BASE_QUERY, described_class.base_variables(here, 'feat/#24+no-such-branch')],
      'pull-requests-24' => [described_class::PULL_REQUESTS_QUERY,
                             described_class.pull_request_variables(here, branch)] }
      .each do |name, (query_text, variables)|
        expect(JSON.parse(fixture("graphql/#{name}.request.json")))
          .to eq('query' => query_text, 'variables' => variables), name
      end
  end

  describe '#base_commit' do
    it "gives the commit the base branch points to, as recorded, or nil when it doesn't exist" do
      expect_base(fixture('graphql/base-master.json'))
      expect_base(fixture('graphql/base-missing.json'), base: 'feat/#24+no-such-branch')

      expect([query.base_commit(here, 'master'), query.base_commit(here, 'feat/#24+no-such-branch')])
        .to eq(['6b9895d961416bbb7561778aff4e651822796e9e', nil])
    end

    it 'fails as a tool when no repository comes back' do
      expect_base({ 'data' => { 'repository' => nil } })

      expect { query.base_commit(here, 'master') }.to raise_error(SkillSupport::UnexpectedResponse)
    end
  end

  describe '#pull_requests' do
    it 'reads the recorded answer for a branch with none open' do
      expect_pull_requests(fixture('graphql/pull-requests-24.json'))

      expect(query.pull_requests(here, branch)).to eq([])
    end

    it 'reads each one with its author and head repository, nil when GitHub names none' do
      expect_pull_requests(
        pull_requests_response([{ 'number' => 30, 'author' => { 'login' => 'sgbett' }, 'authorAssociation' => 'OWNER',
                                  'viewerDidAuthor' => true, 'headRepository' => { 'nameWithOwner' => here } },
                                { 'number' => 31, 'author' => nil, 'authorAssociation' => 'NONE',
                                  'viewerDidAuthor' => false, 'headRepository' => nil }])
      )

      expect(query.pull_requests(here, branch).map(&:to_h))
        .to eq([{ number: 30, head_repository: here,
                  author: SkillSupport::Author.new(login: 'sgbett', association: 'OWNER', viewer_did_author: true) },
                { number: 31, head_repository: nil,
                  author: SkillSupport::Author.new(login: nil, association: 'NONE', viewer_did_author: false) }])
    end

    it 'fails as a tool when they overflow a page' do
      expect_pull_requests(pull_requests_response([], more: true))

      expect { query.pull_requests(here, branch) }.to raise_error(SkillSupport::IncompleteResults)
    end
  end
end
