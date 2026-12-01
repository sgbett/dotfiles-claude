# frozen_string_literal: true

require_relative 'support/closes_calls'

RSpec.describe Do::OpenPullRequests do
  include Do::Testing::ClosesCalls

  let(:view) { Do::IssueView.new(Do::ResultMapping.new(issue_response.fetch('data')).result) }
  let(:github) { SkillSupport::Gh.new(host: 'github.com', runner: fake_runner) }
  let(:stranger) { authored_by('example-stranger', association: 'NONE') }

  def read(nodes = [], **options)
    expect_open_pull_requests(nodes, **options)
    described_class.read(github, view, Do::Testing::ClosesCalls::BRANCH)
  end

  it 'sends the query and variables the fixtures were recorded with, but for the state of #50' do
    request = { 'query' => described_class::QUERY,
                'variables' => described_class.variables(recorded_repository, Do::Testing::ClosesCalls::BRANCH) }

    expect(JSON.parse(fixture('graphql/open-pull-requests-none.request.json'))).to eq(request)
    expect(JSON.parse(fixture('graphql/open-pull-requests-50.request.json')))
      .to eq(request.merge('query' => described_class::QUERY.sub('states: [OPEN]', 'states: [MERGED]')))
  end

  it 'reads the recorded answer for a branch with none open' do
    pull_requests = read(response: JSON.parse(fixture('graphql/open-pull-requests-none.json')))

    expect([pull_requests.to_a, pull_requests.refusal('master'), pull_requests.only]).to eq([[], nil, nil])
  end

  it "reads the recorded #50 with its author's trust, its base and GitHub's closing list" do
    pull_request = read([open_pull_request_node]).only

    expect([pull_request.number, pull_request.verdict.to_h, pull_request.base])
      .to eq([50, { trusted: true, reason: :viewer }, 'master'])
    expect(pull_request.closing_references.map(&:to_h)).to eq([{ repository: recorded_repository, number: 49 }])
  end

  it "takes one whose head is here, in the viewer's own fork or in one GitHub no longer names, and none other" do
    nodes = [open_pull_request_node(51, head: 'sgbett/dotfiles-claude-fork'), open_pull_request_node(52, head: nil),
             open_pull_request_node(53, head: 'example-stranger/dotfiles-claude', by: stranger)]

    expect(read(nodes).to_a.map { |entry| entry[:number] }).to eq([51, 52])
  end

  describe 'what it refuses' do
    it "refuses an untrusted author's, beside a trusted one or not" do
      [[open_pull_request_node(51, by: stranger)], [open_pull_request_node, open_pull_request_node(51, by: stranger)]]
        .each do |nodes|
          pull_requests = read(nodes)

          expect(pull_requests.refusal('master')).to eq(:untrusted_pull_request)
          expect(pull_requests.to_a.last)
            .to eq(number: 51, author: 'example-stranger', trusted: false, trust_reason: :untrusted_association)
        end
    end

    it 'refuses more than one, though each is trusted' do
      expect(read([open_pull_request_node, open_pull_request_node(51)]).refusal('master'))
        .to eq(:several_pull_requests)
    end

    it 'refuses one into a base other than the one given' do
      expect(read([open_pull_request_node(base: 'feat/20-parent')]).refusal('master')).to eq(:pull_request_base_differs)
    end
  end

  it 'fails as a tool when they, or the closing list of one of them, overflow a page' do
    overflowing = open_pull_request_node
    overflowing['closingIssuesReferences']['pageInfo']['hasNextPage'] = true
    full = { 'data' => { 'repository' => { 'pullRequests' => connection([], more: true) } } }

    expect { read([overflowing]) }.to raise_error(SkillSupport::IncompleteResults, /closingIssuesReferences/)
    expect { read(response: full) }.to raise_error(SkillSupport::IncompleteResults, /pullRequests/)
  end

  it "fails as a tool on a closing list entry it can't name" do
    expect { read([open_pull_request_node(closes: [[nil, 24]])]) }.to raise_error(SkillSupport::InvalidIdentifier)
  end
end
