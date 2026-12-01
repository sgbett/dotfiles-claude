# frozen_string_literal: true

require_relative 'support/closes_calls'

# `record closes --branch`, run afresh on a branch whose pull request is
# already open: it brings that pull request's closing lines into line with
# what closes works out now.
RSpec.describe Do::Closes, '--branch' do
  include Do::Testing::ClosesCalls

  let(:branch) { Do::Testing::ClosesCalls::BRANCH }
  let(:issue_body) { "- [x] One\n- [x] Two\n" }
  let(:upstream) { 'example-owner/upstream' }
  let(:waiting) { with_sub_issues(blocked_node(31, open: 1), ledger: "- [x] **L1 One.**\n- [x] #31 Waits\n") }
  let(:ready) { with_sub_issues(sub_issue_node(31), ledger: "- [x] **L1 One.**\n- [x] #31 Ours\n") }
  let(:open_held) { { 'reference' => '#24', 'reasons' => ['sub_issue_open'] } }

  # Runs closes with --branch, then +flags+, on the recorded issue answered
  # with +response+, an issue body of issue_body and the open pull requests
  # +pull_requests+, after which the block expects the pull request's own
  # calls. +signals+ false is a run that stops before the review signals.
  def closes(response = record_response, base: 'master', pull_requests: [open_pull_request_node], flags: [],
             signals: true)
    [base, branch].each { |name| expect_base(name) }
    expect_located(response)
    expect_read(Do::Testing::RecordCalls::ISSUE_PATH, issue_body)
    expect_open_pull_requests(pull_requests)
    yield if block_given?
    expect_review_signals(base) if signals
    record('closes', 'sgbett/dotfiles-claude#24', '--base', base, '--branch', branch, *flags)
  end

  # closes, the pull request's body reading +before+ and, unless +after+ is
  # nil, edited to +after+.
  def sync(response = record_response, before:, after: nil, **options)
    closes(response, **options) do
      expect_read(pull_request_path, before)
      expect_edit(pull_request_path, before, after) if after
    end.last
  end

  def written(output)
    output['pull_request'].values_at('removed', 'added', 'kept', 'written')
  end

  describe 'a line it removes' do
    it 'takes out the line of each issue now held for a reason of substance, as when a sub-issue waits, saying why' do
      output = sync(waiting, before: "Summary\n\nCloses #31\nCloses #24\n", after: "Summary\n\n")

      expect(output['closes_lines']).to eq([])
      expect(written(output)).to eq([[open_held, { 'reference' => '#31', 'reasons' => ['waiting_blocked'] }], [], [],
                                     true])
    end

    it 'leaves alone Closes #99, Fixes #24, a fenced Closes #24 and every other byte' do
      before = "Closes #99\r\nFixes #24\r\n```\r\nCloses #24\r\n```\r\nCloses #24\r\nCloses #31\r\nTrailer"
      after = "Closes #99\r\nFixes #24\r\n```\r\nCloses #24\r\n```\r\nTrailer"

      expect(written(sync(waiting, before: before, after: after)).first.length).to eq(2)
    end

    context 'with a box unverified' do
      let(:issue_body) { "- [x] One\n- [ ] Two\n" }

      it "keeps a line held only as unverified, as an earlier run's QA verified it, naming it and why" do
        output = sync(before: "Closes #24\n")

        expect(written(output))
          .to eq([[], [], [{ 'reference' => '#24', 'reasons' => ['unverified_boxes'], 'unverified' => [2] }], false])
        expect(gh_writes).to eq([])
      end
    end
  end

  describe 'a line it adds' do
    it "adds one for each issue closes newly gives, where the first line was, in the body's line endings" do
      before = "Summary\r\n\r\nCloses #24\r\n"
      output = sync(ready, before: before, after: before.sub('Closes #24', "Closes #31\r\nCloses #24"))

      expect([output['closes_lines'], written(output)]).to eq([['Closes #31', 'Closes #24'], [[], ['#31'], [], true]])
    end

    it 'appends them after a blank line to a body that has none' do
      output = sync(ready, before: '- [x] Tested', after: "- [x] Tested\n\nCloses #31\nCloses #24\n")

      expect(written(output)).to eq([[], ['#31', '#24'], [], true])
    end
  end

  it 'writes nothing when the lines are already right, reordered or duplicated' do
    ["Closes #31\nCloses #24\n", "Closes #24\nCloses #31\n", "Closes #31\nCloses #24\nCloses #31\n"].each do |before|
      expect(written(sync(ready, before: before))).to eq([[], [], [], false])
    end
    expect(gh_writes).to eq([])
  end

  it 'reads the recorded #50 body, whose Closes #49 it leaves alone, and adds the line closes gives' do
    before = JSON.parse(fixture('rest/pull-50.json'))['body']
    _exit_code, output = closes do
      fake_runner.expect_call(['gh', 'api', '--hostname', 'github.com', '-X', 'GET', pull_request_path],
                              stdout: fixture('rest/pull-50.json'))
      expect_edit(pull_request_path, before, "#{before}\nCloses #24\n")
    end

    expect(written(output)).to eq([[], ['#24'], [], true])
  end

  describe 'what GitHub still closes' do
    let(:response) do
      with_sub_issues(sub_issue_node(31), sub_issue_node(8, 'example-owner/hidden', visibility: 'PRIVATE'))
    end

    def closing(*pairs)
      [open_pull_request_node(closes: pairs)]
    end

    it 'names each held issue the closing list has, with no line of its own, as through a sidebar link' do
      output = sync(response, before: "Summary\n", pull_requests: closing([recorded_repository, 24]))

      expect(output['still_closing']).to eq([{ 'reference' => '#24', 'reasons' => %w[sub_issue_open open_elsewhere] }])
      expect(written(output)).to eq([[], [], [], false])
    end

    it 'never names one held for a same number in another repository, nor one whose line it takes out' do
      output = sync(response, before: "Closes #24\n", after: '',
                              pull_requests: closing([recorded_repository, 24], [upstream, 31]))

      expect(output['still_closing']).to eq([])
      expect(written(output).first.map { |held| held['reference'] }).to eq(['#24'])
    end

    it 'names one that may not be named only under session_only' do
      output = sync(response, before: "Summary\n", pull_requests: closing(['example-owner/hidden', 8]))

      expect([output['still_closing'], output['session_only']['still_closing']])
        .to eq([[], [{ 'reference' => 'example-owner/hidden#8', 'reasons' => ['open_elsewhere'] }]])
      expect(JSON.generate(output.except('session_only'))).not_to include('example-owner/hidden')
    end
  end

  describe 'what it refuses' do
    it "stops, reading no body and writing nothing, on an untrusted author's, more than one, or one into another " \
       'base' do
      stranger = authored_by('example-stranger', association: 'NONE')
      { 'untrusted_pull_request' => [open_pull_request_node(51, by: stranger)],
        'several_pull_requests' => [open_pull_request_node, open_pull_request_node(51)],
        'pull_request_base_differs' => [open_pull_request_node(base: 'feat/20-parent')] }.each do |reason, nodes|
        exit_code, output = closes(pull_requests: nodes, signals: false)

        expect([exit_code, output['reason'], output['pull_requests'].length]).to eq([2, reason, nodes.length]), reason
      end
      expect(gh_writes).to eq([])
    end

    it 'stops, writing nothing, when the body changed between the read and the write' do
      exit_code, output = closes(waiting, signals: false) do
        expect_read(pull_request_path, "Closes #24\n")
        expect_read(pull_request_path, "Closes #24\nEdited meanwhile.\n")
      end

      expect([exit_code, output['reason'], gh_writes]).to eq([2, 'body_changed', []])
    end
  end

  it 'reports no pull request, writing nothing, when none is open on the branch, or only one headed elsewhere' do
    elsewhere = open_pull_request_node(51, head: 'example-stranger/dotfiles-claude')

    [[], [elsewhere]].each do |nodes|
      output = closes(pull_requests: nodes).last

      expect(output.values_at('closes_lines', 'pull_request', 'still_closing')).to eq([['Closes #24'], nil, []])
    end
    expect(gh_writes).to eq([])
  end

  it 'reports what it would change on a dry run, writing nothing and taking no lock' do
    output = sync(waiting, before: "Closes #31\nCloses #24\n", flags: ['--dry-run'])

    expect([written(output).first.length, *written(output).drop(1), output['pull_request']['dry_run']])
      .to eq([2, [], [], false, true])
    expect([gh_writes, File.exist?(lock_directory)]).to eq([[], false])
  end

  it 'changes nothing into a base other than the default branch, where GitHub ignores closing lines' do
    output = closes(ready, base: 'feat/20-parent', pull_requests: [open_pull_request_node(base: 'feat/20-parent')]).last

    expect(output.values_at('closes_lines', 'close_by_hand')).to eq([[], [31, 24]])
    expect([output['pull_request'], output['still_closing'], gh_writes])
      .to eq([{ 'number' => 50, 'removed' => [], 'added' => [], 'kept' => [], 'written' => false, 'dry_run' => false },
              [], []])
  end

  it "holds the issue's lock while it writes, and gives its fields after what is held open" do
    output = sync(ready, before: "Closes #31\nCloses #24\n")

    expect(output.keys).to eq(%w[status base default_branch base_is_default closes_lines close_by_hand criteria held
                                 pull_request still_closing copilot_review ci draft_default session_only])
    expect([File.exist?(lock_path), output['session_only']]).to eq([true, { 'held' => [], 'still_closing' => [] }])
  end
end
