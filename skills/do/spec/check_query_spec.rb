# frozen_string_literal: true

require_relative 'support/check_calls'

RSpec.describe Do::CheckQuery do
  include Do::Testing::CheckCalls

  subject(:query) { described_class.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner)) }

  let(:here) { Do::Testing::CheckCalls::HERE }

  def issue_response(type: 'Issue', home: here, issue_home: here)
    node = { '__typename' => type }
    node['repository'] = { 'nameWithOwner' => issue_home } if type == 'Issue'
    { 'data' => { 'viewer' => { 'login' => 'sgbett' },
                  'repository' => { 'nameWithOwner' => home, 'issueOrPullRequest' => node } } }
  end

  it 'sends the query and variables the fixture was recorded with' do
    expect(JSON.parse(fixture('graphql/check-issue-24.request.json')))
      .to eq('query' => described_class::ISSUE_QUERY, 'variables' => described_class.issue_variables(here, 24))
  end

  describe '#issue' do
    it 'reads the recorded issue, with the viewer, the repository as GitHub names it and its default branch' do
      expect_issue_step

      expect(query.issue(here, 24).to_h).to eq(kind: :issue, viewer: 'sgbett', repository: here,
                                               default_branch: 'master')
    end

    it 'gives no default branch for a repository with no commits, which has none' do
      response = issue_response
      response['data']['repository']['defaultBranchRef'] = nil
      expect_issue_step(response: response)

      expect(query.issue(here, 24).default_branch).to be_nil
    end

    it "gives the repository's current name for an old one, as GitHub resolves a rename" do
      expect_issue_step(repository: 'example-old-owner/old-name')

      expect(query.issue('example-old-owner/old-name', 24).repository).to eq(here)
    end

    it 'tells a pull request, and an issue that now lives in another repository' do
      expect_issue_step(response: issue_response(type: 'PullRequest'))
      expect_issue_step(response: issue_response(issue_home: 'example-owner/new-home'))

      expect([query.issue(here, 24).kind, query.issue(here, 24).kind]).to eq(%i[pull_request moved])
    end

    it 'tells a number that names nothing, as recorded, and a repository that is not there' do
      expect_issue_step(response: fixture('graphql/missing-issue.json'), number: 99_999, exit_status: 1)
      expect_issue_step(response: { 'data' => { 'viewer' => { 'login' => 'sgbett' }, 'repository' => nil },
                                    'errors' => [{ 'type' => 'NOT_FOUND', 'path' => ['repository'],
                                                   'message' => 'x' }] },
                        repository: 'example-owner/nothing', exit_status: 1)

      expect([query.issue(here, 99_999).kind, query.issue('example-owner/nothing', 24).kind])
        .to eq(%i[missing_issue missing_repository])
    end

    it 'fails as a tool on any other error, or an answer it cannot read' do
      expect_issue_step(response: issue_response.merge('errors' => [{ 'type' => 'FORBIDDEN', 'message' => 'No' }]),
                        exit_status: 1)
      expect_issue_step(response: { 'data' => { 'viewer' => nil, 'repository' => { 'nameWithOwner' => here } } })
      expect_issue_step(response: { 'data' => { 'viewer' => nil, 'repository' => {} } })
      expect_issue_step(response: { 'data' => { 'viewer' => nil, 'repository' => nil } })

      expect { query.issue(here, 24) }.to raise_error(SkillSupport::GraphqlError)
      expect { query.issue(here, 24) }.to raise_error(SkillSupport::UnexpectedResponse, /neither an issue/)
      2.times { expect { query.issue(here, 24) }.to raise_error(SkillSupport::UnexpectedResponse, /nameless/) }
    end
  end
end
