# frozen_string_literal: true

require_relative 'support/ci_signal_calls'

RSpec.describe Do::CiSignal do
  include Do::Testing::CiSignalCalls

  subject(:signal) { described_class.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner)) }

  let(:here) { 'sgbett/dotfiles-claude' }
  let(:sdk) { 'sgbett/bsv-ruby-sdk' }

  def read(repository = here, base: 'master')
    signal.read(repository, base: base)
  end

  it 'sends the query and variables the fixtures were recorded with' do
    { 'ci-signal-none' => here, 'ci-signal-present' => sdk }.each do |name, repository|
      expect(JSON.parse(fixture("graphql/#{name}.request.json")))
        .to eq('query' => described_class::QUERY, 'variables' => described_class.variables(repository, 'master')), name
    end
  end

  describe 'as recorded' do
    it 'finds no CI in this repository, whose latest merge into master had no check rollup on its head' do
      expect_ci_signal

      expect(read.to_h).to eq(present: false, pull_request: 47)
    end

    it 'finds CI in a repository whose latest merge had checks, though GitHub listed another merge first' do
      expect_ci_signal(repository: sdk, response: fixture('graphql/ci-signal-present.json'))
      first_listed = JSON.parse(fixture('graphql/ci-signal-present.json'))
                         .dig('data', 'repository', 'pullRequests', 'nodes', 0, 'number')

      expect([read(sdk).to_h, first_listed]).to eq([{ present: true, pull_request: 932 }, 872])
    end
  end

  describe 'the latest merge' do
    it 'is the one merged last, not the first listed, whatever the others had on their heads' do
      expect_ci_signal(response: ci_response([ci_node(40, '2026-11-01T09:00:00Z', checks: 3),
                                              ci_node(41, '2026-11-02T09:00:00Z')]))
      expect_ci_signal(response: ci_response([ci_node(41, '2026-11-01T09:00:00Z'),
                                              ci_node(40, '2026-11-02T09:00:00Z', checks: 3)]))

      expect([read.to_h, read.to_h]).to eq([{ present: false, pull_request: 41 }, { present: true, pull_request: 40 }])
    end

    it 'is the greater number of two merged in the same second' do
      expect_ci_signal(response: ci_response([ci_node(41, '2026-11-01T09:00:00Z'),
                                              ci_node(42, '2026-11-01T09:00:00Z', checks: 1)]))

      expect(read.to_h).to eq(present: true, pull_request: 42)
    end

    it 'with a rollup of no checks is no CI' do
      expect_ci_signal(response: ci_response([ci_node(41, '2026-11-01T09:00:00Z', checks: 0)]))

      expect(read.to_h).to eq(present: false, pull_request: 41)
    end
  end

  it 'finds no CI, naming no pull request, for a base nothing has been merged into' do
    expect_ci_signal(base: 'feat/#49+new', response: ci_response([]))

    expect(read(base: 'feat/#49+new').to_h).to eq(present: false, pull_request: nil)
  end

  describe 'a read that fails' do
    # A pull request whose commits came back as +commits+.
    def with_commits(commits)
      ci_node(41, '2026-11-01T09:00:00Z').merge('commits' => commits)
    end

    let(:headless) do
      [nil, {}, { 'nodes' => 'x' }, { 'nodes' => [] }, { 'nodes' => [nil] }, { 'nodes' => [{ 'commit' => nil }] },
       { 'nodes' => [{}] }]
        .map { |commits| [ci_response([with_commits(commits)]), /without its head/] }
    end
    let(:uncounted) do
      [{ 'nodes' => [{ 'commit' => {} }] },
       { 'nodes' => [{ 'commit' => { 'statusCheckRollup' => 7 } }] },
       { 'nodes' => [{ 'commit' => { 'statusCheckRollup' => { 'contexts' => nil } } }] },
       { 'nodes' => [{ 'commit' => { 'statusCheckRollup' => { 'contexts' => { 'totalCount' => '5' } } } }] }]
        .map { |commits| [ci_response([with_commits(commits)]), /without its count of checks/] }
    end

    it 'fails as a tool on an answer it cannot read, never guessing either way' do
      [[{ 'data' => { 'repository' => nil } }, /no repository/],
       [{ 'data' => { 'repository' => { 'pullRequests' => { 'nodes' => {} } } } }, /something other than a list/],
       [ci_response([1]), /something other than a list/],
       [ci_response([ci_node(41, nil, checks: 1)]), /without its number or merge time/],
       [ci_response([ci_node(nil, '2026-11-01T09:00:00Z', checks: 1)]), /without its number or merge time/],
       *headless, *uncounted]
        .each do |response, message|
          expect_ci_signal(response: response)

          expect { read }.to raise_error(SkillSupport::UnexpectedResponse, message), response.inspect
        end
    end

    it 'fails as a tool when gh fails or GitHub answers with errors' do
      expect_ci_signal(response: '', exit_status: 1, stderr: "gh: Could not resolve to a Repository\n")
      expect_ci_signal(response: { 'data' => nil, 'errors' => [{ 'type' => 'FORBIDDEN', 'message' => 'No' }] },
                       exit_status: 1)

      expect { read }.to raise_error(SkillSupport::GhError)
      expect { read }.to raise_error(SkillSupport::GraphqlError)
    end
  end
end
