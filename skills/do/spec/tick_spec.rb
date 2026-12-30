# frozen_string_literal: true

require_relative 'support/record_calls'

RSpec.describe Do::Tick do
  include Do::Testing::RecordCalls

  let(:ledger_path) { Do::Testing::RecordCalls::LEDGER_PATH }
  let(:issue_path) { Do::Testing::RecordCalls::ISSUE_PATH }
  let(:ledger) do
    <<~MARKDOWN
      ## Breakdown
      ```markdown
      - [ ] **L1 Quoted, not the item.**
      ```
      - [ ] **L1 One.**
        - [ ] **L2 a nested detail**
      - [x] **L2 Two.**
      - [ ] **L3 Three.**
    MARKDOWN
  end

  # Expects the issue query, answered with +response+, then the calls the
  # block expects, and ticks +flags+.
  def tick(flags, response = record_response(ledger: ledger), dry_run: false)
    expect_located(response)
    yield if block_given?
    record('tick', 'sgbett/dotfiles-claude#24', *flags, *('--dry-run' if dry_run))
  end

  def tick_ledger(ids, response = record_response(ledger: ledger), dry_run: false, &)
    tick(['--ledger', ids], response, dry_run: dry_run, &)
  end

  # Ticks +positions+ in an issue body whose digest facts gave as +digest+.
  def tick_issue(positions, response = record_response, digest: boxes_digest(body), dry_run: false, &)
    tick(['--issue-boxes', positions, '--boxes-digest', digest], response, dry_run: dry_run, &)
  end

  describe 'the ledger' do
    it "ticks exactly the boxes named, outside code fences, and changes nothing else's bytes" do
      before = "#{Do::Testing::RecordCalls::MARKER}#{ledger}"
      after = before.sub('- [ ] **L1 One.**', '- [x] **L1 One.**').sub('- [ ] **L3', '- [x] **L3')

      exit_code, output = tick_ledger('L1,L3') { expect_edit(ledger_path, before, after) }

      expect([exit_code, output]).to eq([0, { 'status' => 'proceed', 'target' => 'ledger', 'flipped' => %w[L1 L3],
                                              'already' => [], 'waiting' => [], 'dry_run' => false }])
      expect(after.lines - before.lines).to eq(["- [x] **L1 One.**\n", "- [x] **L3 Three.**\n"])
    end

    it 'reports a box already ticked, and writes nothing when every box named is' do
      exit_code, output = tick_ledger('L2')

      expect([exit_code, output.values_at('flipped', 'already'), gh_writes]).to eq([0, [[], ['L2']], []])
    end

    it 'stops, writing nothing, when a box named is missing or ambiguous' do
      [['L1,L9', ['L9']], ['L4', ['L4']]].each do |ids, missing|
        exit_code, output = tick_ledger(ids, record_response(ledger: "#{ledger}- [ ] **L4 Again.**\n- [ ] **L4**\n"))

        expect([exit_code, output['reason'], output['missing']]).to eq([2, 'box_missing', missing]), ids
      end
      expect(gh_writes).to eq([])
    end

    it 'stops, writing nothing, when the ledger changed between the read and the write' do
      changed = "#{Do::Testing::RecordCalls::MARKER}#{ledger}- [ ] **L4 Added meanwhile.**\n"

      exit_code, output = tick_ledger('L1') { expect_read(ledger_path, changed) }

      expect([exit_code, output['reason'], gh_writes]).to eq([2, 'body_changed', []])
    end

    it 'fails as a tool when what it wrote does not read back' do
      before = "#{Do::Testing::RecordCalls::MARKER}#{ledger}"
      after = before.sub('- [ ] **L1 One.**', '- [x] **L1 One.**')

      expect { tick_ledger('L1') { expect_edit(ledger_path, before, after, read_back: before) } }
        .to raise_error(SkillSupport::UnexpectedResponse, /doesn't read back as written/)
    end

    it 'reports what would flip on a dry run, reading and writing nothing more' do
      exit_code, output = tick_ledger('L1,L2', dry_run: true)

      expect([exit_code, output.values_at('flipped', 'already', 'dry_run')]).to eq([0, [['L1'], ['L2'], true]])
      expect(fake_runner.calls.length).to eq(4)
    end

    it 'stops, naming the line, when a line reads like a box it cannot place, writing nothing' do
      exit_code, output = tick_ledger('L1', record_response(ledger: "#{ledger}[ ] **L4 No list marker.**\n"))

      expect([exit_code, output.values_at('reason', 'target', 'lines')])
        .to eq([2, ['ambiguous_checkbox', 'ledger', [10]]])
      expect(gh_writes).to eq([])
    end
  end

  describe 'a ledger box whose sub-issue waits to be built' do
    let(:upstream) { 'example-owner/upstream' }

    # The recorded issue with sub-issues +nodes+ and a ledger of L1 and a box
    # for each, #31's marked +mark+.
    def waiting_response(*nodes, mark: ' ')
      record_response(ledger: "- [ ] **L1 One.**\n- [#{mark}] #31 A\n- [ ] #32 B\n- [ ] #{upstream}#5 C\n") do |issue|
        issue['subIssues'] = connection(nodes)
      end
    end

    # Ticks +ids+ in +response+'s ledger, expecting one write that ticks only
    # the boxes starting with each of +ticked+, or no write for none.
    def tick_past(response, ids, ticked: [])
      before = ledger_text(response)
      after = ticked.reduce(before) { |text, start| text.sub("- [ ] #{start}", "- [x] #{start}") }
      tick_ledger(ids, response) { expect_edit(ledger_path, before, after) unless after == before }
    end

    def waiting(*reasons, ticked: false)
      [{ 'reference' => '#31', 'reasons' => reasons, 'ticked' => ticked }]
    end

    it 'is left unticked, the others ticked and it named with why: a discovery, one with an open blocker, or ' \
       "an untrusted author's, though closed" do
      stranger = authored_by('example-stranger', association: 'NONE')
      nodes = { blocked_node(31, labels: ['discovery']) => %w[waiting_discovery],
                blocked_node(31, open: 1) => %w[waiting_blocked],
                blocked_node(31, labels: ['discovery'], states: ['OPEN']) => %w[waiting_discovery waiting_blocked],
                blocked_node(31, open: 1, by: stranger).merge('state' => 'CLOSED') => %w[waiting_blocked] }

      nodes.each do |node, reasons|
        exit_code, output = tick_past(waiting_response(node, blocked_node(32)), 'L1,#31,#32', ticked: ['**L1', '#32'])

        expect([exit_code, output]).to eq([0, { 'status' => 'proceed', 'target' => 'ledger', 'flipped' => %w[L1 #32],
                                                'already' => [], 'waiting' => waiting(*reasons), 'dry_run' => false }])
      end
    end

    it 'is named as ticked, and left so, when it is ticked already' do
      response = waiting_response(blocked_node(31, open: 1), mark: 'x')
      exit_code, output = tick_past(response, '#31,L1', ticked: ['**L1'])

      expect([exit_code, output.values_at('flipped', 'already', 'waiting')])
        .to eq([0, [['L1'], [], waiting('waiting_blocked', ticked: true)]])
    end

    it 'goes on, writing nothing, when every box named waits' do
      exit_code, output = tick_past(waiting_response(blocked_node(31, open: 1)), '#31')

      expect([exit_code, output.values_at('status', 'flipped', 'waiting'), gh_writes])
        .to eq([0, ['proceed', [], waiting('waiting_blocked')], []])
    end

    it 'is named on a dry run too' do
      exit_code, output = tick_ledger('L1,#31', waiting_response(blocked_node(31, open: 1)), dry_run: true)

      expect([exit_code, output.values_at('flipped', 'waiting', 'dry_run')])
        .to eq([0, [['L1'], waiting('waiting_blocked'), true]])
    end

    it "is ticked once it no longer waits: its label gone, its blockers closed, or closed itself, a trusted author's" do
      closed = blocked_node(31, labels: ['discovery'], open: 1).merge('state' => 'CLOSED')

      [blocked_node(31, labels: ['project:hlr']), blocked_node(31, states: ['CLOSED']), closed].each do |node|
        output = tick_past(waiting_response(node), '#31', ticked: ['#31']).last

        expect(output.values_at('flipped', 'waiting')).to eq([['#31'], []])
      end
    end

    it 'is ticked as any other for one in another repository, which is never built here' do
      elsewhere = blocked_node(5, upstream, labels: ['discovery'], open: 1)
      output = tick_past(waiting_response(elsewhere), "#{upstream}#5", ticked: ["#{upstream}#5"]).last

      expect(output.values_at('flipped', 'waiting')).to eq([["#{upstream}#5"], []])
    end
  end

  describe 'the issue body' do
    let(:body) { "Intro\r\n- [ ] One\r\n```\r\n- [ ] Quoted\r\n```\r\n* [X] Two\r\n- [ ] Three" }

    it 'ticks boxes by position, keeping its line endings, once its fresh copy matches' do
      after = body.sub('- [ ] One', '- [x] One').sub('- [ ] Three', '- [x] Three')
      output = tick_issue('1,3,2') do
        expect_read(issue_path, body)
        expect_edit(issue_path, body, after)
      end.last

      expect(output.values_at('target', 'flipped', 'already')).to eq(['issue_body', [1, 3], [2]])
    end

    it 'stops on a position no box outside a fence holds' do
      output = tick_issue('4') { expect_read(issue_path, body) }.last

      expect(output.values_at('reason', 'missing')).to eq(['box_missing', [4]])
    end

    it "stops, never reading the body, when the issue's author isn't trusted" do
      response = record_response { |issue| issue.merge!(authored_by('example-stranger', association: 'CONTRIBUTOR')) }

      exit_code, output = tick_issue('1', response)

      expect([exit_code, output['reason'], fake_runner.calls.length]).to eq([2, 'untrusted_issue_author', 4])
    end

    it 'counts the boxes GitHub renders, nested ones included, and ticks each at its own mark' do
      body = "1. [ ] One\n2. [ ] Two\n   - [ ] a detail\n\n <!-- - [ ] hidden -->\n - [ ] Three\n"
      after = body.sub('1. [ ] One', '1. [x] One').sub('- [ ] a detail', '- [x] a detail')
                  .sub(' - [ ] Three', ' - [x] Three')
      output = tick_issue('4,3,1', digest: boxes_digest(body)) do
        expect_read(issue_path, body)
        expect_edit(issue_path, body, after)
      end.last

      expect(output.values_at('flipped', 'already')).to eq([[4, 3, 1], []])
    end

    it 'ticks past an edit elsewhere in the body since facts counted its boxes, writing from its fresh copy' do
      edited = "#{body}\r\n\r\nA note added meanwhile.\r\n"
      after = edited.sub('- [ ] One', '- [x] One')
      output = tick_issue('1') do
        expect_read(issue_path, edited)
        expect_edit(issue_path, edited, after)
      end.last

      expect(output.values_at('target', 'flipped')).to eq(['issue_body', [1]])
    end

    it "stops, writing nothing, when the body's boxes aren't the ones facts counted the positions in" do
      edited = body.sub('- [ ] One', "- [ ] Inserted\r\n- [ ] One")
      exit_code, output = tick_issue('1') { expect_read(issue_path, edited) }

      expect([exit_code, output['reason'], gh_writes]).to eq([2, 'body_changed', []])
    end

    it 'stops, naming the lines, when the body holds a line that reads like a box it cannot place' do
      body = "- [ ] One\n[ ] Two\n-\t[ ] Three\n"
      exit_code, output = tick_issue('1', digest: boxes_digest(body)) { expect_read(issue_path, body) }

      expect([exit_code, output.values_at('reason', 'target', 'lines'), gh_writes])
        .to eq([2, ['ambiguous_checkbox', 'issue_body', [2, 3]], []])
    end
  end

  describe 'the lock' do
    it 'is taken to write, its file left in the common git directory' do
      before = "#{Do::Testing::RecordCalls::MARKER}#{ledger}"
      tick_ledger('L1') { expect_edit(ledger_path, before, before.sub('- [ ] **L1 One.**', '- [x] **L1 One.**')) }

      expect(Dir.children(lock_directory)).to eq([File.basename(lock_path)])
    end

    it 'is never taken on a dry run, which creates no lock file' do
      expect(tick_ledger('L1', dry_run: true).last['dry_run']).to be(true)
      expect(File).not_to exist(lock_directory)
    end
  end

  # Only preflight facts stops on what the issue is; a record call runs
  # inside a run facts has cleared, and stopping it could strand pushed work.
  describe 'an issue preflight facts would stop on' do
    it 'ticks a discovery-labelled or blocked issue, or one with a discovery above it, as any other' do
      parent = issue_node(20, recorded_repository)
      before = "#{Do::Testing::RecordCalls::MARKER}#{ledger}"
      after = before.sub('- [ ] **L1 One.**', '- [x] **L1 One.**')
      changes = [->(issue) { issue['labels'] = connection([{ 'name' => 'discovery' }]) },
                 ->(issue) { issue['parent'] = issue_node(20, recorded_repository, labels: ['discovery']) },
                 ->(issue) { issue['parent'] = beneath(parent, ancestor_node(10, labels: ['discovery'])) },
                 ->(issue) { block!(issue, 1, [blocker_node(30)]) }]

      changes.each do |change|
        response = record_response(ledger: ledger) { |issue| change.call(issue) }
        exit_code, output = tick_ledger('L1', response) { expect_edit(ledger_path, before, after) }

        expect([exit_code, output['flipped']]).to eq([0, ['L1']])
      end
    end
  end
end
