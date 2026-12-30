# frozen_string_literal: true

require_relative 'support/closes_calls'

RSpec.describe Do::Closes do
  include Do::Testing::ClosesCalls

  let(:upstream) { 'example-owner/upstream' }
  let(:body) { "## Acceptance criteria\n\n- [ ] One\n  - [ ] a detail\n- [ ] Two\n```\n- [ ] Quoted\n```\n" }
  let(:copilot) { {} }
  let(:ci) { {} }
  let(:copilot_signal) { { rules: fixture('rest/branch-rules-copilot.json'), instructions: "# Review\n" } }

  # Runs closes on the recorded issue answered with +response+ and, unless
  # its criteria live in the ledger, an issue body of +body+; any verified
  # boxes come with the body's digest, as facts gave it. The Copilot signal
  # answers with +copilot+ (CopilotSignalCalls) and CI with +ci+
  # (CiSignalCalls), unless +copilot+ is nil, for a run that stops before
  # reading either.
  def closes(response = record_response, body: self.body, base: 'master', items: nil, boxes: nil)
    expect_base(base)
    expect_located(response)
    expect_read(Do::Testing::RecordCalls::ISSUE_PATH, body) if body
    expect_review_signals(base, copilot, ci) if copilot
    record('closes', 'sgbett/dotfiles-claude#24', '--base', base, *(['--verified-items', items] if items),
           *(['--verified-boxes', boxes, '--boxes-digest', boxes_digest(body)] if boxes))
  end

  # closes with every box verified, once the body facts counted them in has
  # become +edited+.
  def closes_after(edited, base: 'master')
    expect_base(base)
    expect_located(record_response)
    expect_read(Do::Testing::RecordCalls::ISSUE_PATH, edited)
    expect_review_signals(base)
    record('closes', 'sgbett/dotfiles-claude#24', '--base', base, '--verified-boxes', '1,2,3',
           '--boxes-digest', boxes_digest(body))
  end

  # closes with every acceptance box verified, then with the criteria in
  # the ledger instead; QA verified +items+ either way.
  def in_both_modes(response, items: 'L1', **options)
    [closes(response, boxes: '1,2,3', items: items, **options).last,
     closes(response, body: '', items: items, **options).last]
  end

  describe "the issue's acceptance boxes" do
    it 'closes the issue once QA verified every box outside code fences, a nested one included' do
      exit_code, output = closes(boxes: '1,2,3')

      expect([exit_code, output['status'], output['criteria']]).to eq([0, 'proceed', 'issue_boxes'])
      expect(output.values_at('closes_lines', 'close_by_hand', 'held')).to eq([['Closes #24'], [], []])
    end

    it 'holds the issue open while one box is unverified, saying which' do
      _exit_code, output = closes(boxes: '1,3')

      expect([output['closes_lines'], output['held']])
        .to eq([[], [{ 'reference' => '#24', 'reasons' => ['unverified_boxes'], 'unverified' => [2] }]])
    end

    it 'counts a box already ticked as verified by an earlier run' do
      _exit_code, output = closes(body: "- [x] One\n- [ ] Two\n", boxes: '2')

      expect(output['closes_lines']).to eq(['Closes #24'])
    end

    it "holds the issue open on a box GitHub renders at the top level, however it's marked or indented" do
      _exit_code, output = closes(body: "1. [ ] One\n  - [ ] Two\n<!--\n- [ ] Not rendered\n-->\n", boxes: '1')

      expect(output['held']).to eq([{ 'reference' => '#24', 'reasons' => ['unverified_boxes'], 'unverified' => [2] }])
    end

    it 'takes every ledger item instead when the body holds no box' do
      response = record_response(ledger: "- [ ] **L1 One.**\n- [x] **L2 Two.**\n- [ ] Plain\n")

      held = closes(response, body: "No boxes.\n```\n- [ ] Quoted\n```\n", items: 'L1').last
      closed = closes(response, body: '', items: 'L1,P3').last

      expect(held.values_at('criteria', 'held'))
        .to eq(['ledger_items', [{ 'reference' => '#24', 'reasons' => ['unverified_items'], 'unverified' => ['P3'] }]])
      expect(closed['closes_lines']).to eq(['Closes #24'])
    end

    it 'closes one with a discovery above it as any other, as only preflight facts stops on that' do
      response = record_response do |issue|
        issue['parent'] = beneath(issue_node(20, recorded_repository), ancestor_node(10, labels: ['discovery']))
      end

      expect(closes(response, boxes: '1,2,3').last.values_at('status', 'closes_lines'))
        .to eq(['proceed', ['Closes #24']])
    end

    it "takes the ledger's items, never reading the body, when the issue's author isn't trusted" do
      adopted = "- [ ] **L1 One.**\n### Adopted acceptance criteria\n- [ ] **L2 Two.**\n"
      response = record_response(ledger: adopted) do |issue|
        issue.merge!(authored_by('example-stranger', association: 'NONE'))
      end

      exit_code, output = closes(response, body: nil, items: 'L1,L2', boxes: '1')

      expect([exit_code, output['criteria'], output['closes_lines']]).to eq([0, 'ledger_items', ['Closes #24']])
    end
  end

  describe 'sub-issues in another repository' do
    it 'holds the issue open while one is open, naming it' do
      _exit_code, output = closes(with_sub_issues(sub_issue_node(5, upstream)), boxes: '1,2,3')

      expect(output['closes_lines']).to eq([])
      expect(output['held']).to eq([{ 'reference' => '#24', 'reasons' => ['open_elsewhere'] },
                                    { 'reference' => 'example-owner/upstream#5', 'reasons' => ['open_elsewhere'] }])
    end

    it 'closes the issue once the sub-issue is closed' do
      _exit_code, output = closes(with_sub_issues(sub_issue_node(5, upstream, state: 'CLOSED')), boxes: '1,2,3')

      expect(output.values_at('closes_lines', 'held')).to eq([['Closes #24'], []])
    end

    it "holds the issue open for one whose author isn't trusted, even when it is closed" do
      stranger = sub_issue_node(5, upstream, state: 'CLOSED', by: authored_by('example-stranger', association: 'NONE'))
      _exit_code, output = closes(with_sub_issues(stranger), boxes: '1,2,3')

      expect(output.values_at('closes_lines', 'held'))
        .to eq([[], [{ 'reference' => '#24', 'reasons' => ['untrusted_elsewhere'] },
                     { 'reference' => 'example-owner/upstream#5', 'reasons' => ['untrusted_elsewhere'] }]])
    end

    it 'names one in a repository that may not be named only under session_only' do
      hidden = sub_issue_node(8, 'example-owner/hidden', visibility: 'PRIVATE')
      _exit_code, output = closes(with_sub_issues(hidden), boxes: '1,2,3')

      expect([output['held'], output['session_only']])
        .to eq([[{ 'reference' => '#24', 'reasons' => ['open_elsewhere'] }],
                { 'held' => [{ 'reference' => 'example-owner/hidden#8', 'reasons' => ['open_elsewhere'] }] }])
      expect(JSON.generate(output.except('session_only'))).not_to include('example-owner/hidden')
    end
  end

  describe "this repository's sub-issues" do
    let(:ledger) { "- [ ] **L1 One.**\n- [ ] #31 Ours\n- [x] #32 Done before\n" }
    let(:response) do
      with_sub_issues(sub_issue_node(31), sub_issue_node(32), sub_issue_node(33), ledger: ledger)
    end

    it 'closes each in the ledger whose box QA verified or an earlier run ticked, beside the issue' do
      response = with_sub_issues(sub_issue_node(31), sub_issue_node(32), ledger: ledger)

      in_both_modes(response, items: 'L1,#31').each do |output|
        expect(output.values_at('closes_lines', 'held')).to eq([['Closes #31', 'Closes #32', 'Closes #24'], []])
      end
    end

    it 'holds the issue open for one whose box is unverified and one not in the ledger, closing what it can' do
      _exit_code, output = closes(response, boxes: '1,2,3')

      expect([output['closes_lines'], output['held']])
        .to eq([['Closes #32'], [{ 'reference' => '#24', 'reasons' => ['sub_issue_open'] },
                                 { 'reference' => '#31', 'reasons' => ['unverified_items'] },
                                 { 'reference' => '#33', 'reasons' => ['not_in_ledger'] }]])
    end
  end

  describe 'the issue while a sub-issue here is open' do
    let(:open_held) { { 'reference' => '#24', 'reasons' => ['sub_issue_open'] } }

    it 'holds it open for one not in the ledger, whoever wrote it, every box and item verified' do
      stranger = sub_issue_node(31, by: authored_by('example-stranger', association: 'NONE'))

      [sub_issue_node(31), stranger].each do |node|
        in_both_modes(with_sub_issues(node)).each do |output|
          expect(output.values_at('closes_lines', 'held'))
            .to eq([[], [open_held, { 'reference' => '#31', 'reasons' => ['not_in_ledger'] }]])
        end
      end
    end

    it "holds it open for one whose ledger box is unticked and unverified, beside the ledger's own reason" do
      response = with_sub_issues(sub_issue_node(31), ledger: "- [ ] **L1 One.**\n- [ ] #31 Ours\n")
      boxes, items = in_both_modes(response)
      sub_issue = { 'reference' => '#31', 'reasons' => ['unverified_items'] }

      expect([boxes, items].map { |output| output['closes_lines'] }).to eq([[], []])
      expect(boxes['held']).to eq([open_held, sub_issue])
      expect(items['held'])
        .to eq([{ 'reference' => '#24', 'reasons' => %w[unverified_items sub_issue_open], 'unverified' => ['#31'] },
                sub_issue])
    end

    it 'never closes one with an open sub-issue of its own, a parent held open as the issue is, its box verified' do
      own = with_own_sub_issues(sub_issue_node(31), %w[CLOSED OPEN])
      response = with_sub_issues(own, ledger: "- [ ] **L1 One.**\n- [x] #31 Ours\n")

      in_both_modes(response).each do |output|
        expect(output.values_at('closes_lines', 'held'))
          .to eq([[], [open_held, { 'reference' => '#31', 'reasons' => ['sub_issue_open'] }]])
      end
    end

    it 'closes one whose own sub-issues are all closed, or that has none, beside the issue' do
      [with_own_sub_issues(sub_issue_node(31), %w[CLOSED CLOSED]), sub_issue_node(31)].each do |node|
        response = with_sub_issues(node, ledger: "- [ ] **L1 One.**\n- [ ] #31 Ours\n")

        in_both_modes(response, items: 'L1,#31').each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([['Closes #31', 'Closes #24'], []])
        end
      end
    end

    it 'names why it waits beside its own open sub-issue' do
      own = with_own_sub_issues(blocked_node(31, open: 1), [nil])
      response = with_sub_issues(own, ledger: "- [ ] **L1 One.**\n- [x] #31 Ours\n")

      in_both_modes(response).each do |output|
        expect(output['held'])
          .to eq([open_held, { 'reference' => '#31', 'reasons' => %w[waiting_blocked sub_issue_open] }])
      end
    end

    it 'leaves it off close_by_hand on a base other than the default branch' do
      in_both_modes(with_sub_issues(sub_issue_node(31)), base: 'feat/20-parent').each do |output|
        expect(output.values_at('closes_lines', 'close_by_hand', 'held'))
          .to eq([[], [], [open_held, { 'reference' => '#31', 'reasons' => ['not_in_ledger'] }]])
      end
    end
  end

  # Whoever wrote an issue can close it, so only a trusted author's closing
  # settles a sub-issue (IssueView#settled?); QA settles anyone else's.
  describe "this repository's closed sub-issues" do
    let(:untrusted) { [authored_by('example-stranger', association: 'NONE'), authored_by(nil)] }
    let(:unverified_ledger) { "- [ ] **L1 One.**\n- [ ] #31 Closed\n" }
    let(:closed_held) { %w[#24 #31].map { |reference| held(reference, 'sub_issue_closed_author_untrusted') } }

    def closed(by: viewer_authored)
      sub_issue_node(31, state: 'CLOSED', by: by)
    end

    def held(reference, *reasons, **fields)
      { 'reference' => reference, 'reasons' => reasons, **fields }
    end

    it "closes the issue past a trusted author's, its ledger box unticked and unverified, or with none" do
      ["- [ ] **L1 One.**\n", unverified_ledger].each do |ledger|
        in_both_modes(with_sub_issues(closed, ledger: ledger)).each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([['Closes #24'], []]), ledger
        end
      end
    end

    it "holds the issue open for an untrusted author's or a deleted account's whose ledger box is unverified, " \
       'under a reason of its own' do
      untrusted.each do |by|
        boxes, items = in_both_modes(with_sub_issues(closed(by: by), ledger: unverified_ledger))

        expect([boxes, items].map { |output| output['closes_lines'] }).to eq([[], []])
        expect(boxes['held']).to eq(closed_held)
        expect(items['held'])
          .to eq([held('#24', 'unverified_items', 'sub_issue_closed_author_untrusted', 'unverified' => ['#31']),
                  closed_held.last])
      end
    end

    it 'holds the issue open for either with no ledger box, and by hand on a base other than the default branch' do
      untrusted.each do |by|
        response = with_sub_issues(closed(by: by))

        [*in_both_modes(response), *in_both_modes(response, base: 'feat/20-parent')].each do |output|
          expect(output.values_at('closes_lines', 'close_by_hand', 'held')).to eq([[], [], closed_held])
        end
      end
    end

    it 'closes the issue once QA has verified the ledger box, now or in an earlier run, whoever wrote it' do
      ticked = unverified_ledger.sub('- [ ] #31', '- [x] #31')

      [viewer_authored, *untrusted].product([[unverified_ledger, 'L1,#31'], [ticked, 'L1']]).each do |by, (ledger, ids)|
        in_both_modes(with_sub_issues(closed(by: by), ledger: ledger), items: ids).each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([['Closes #31', 'Closes #24'], []])
        end
      end
    end

    it "holds the issue open for an untrusted author's, its box verified, while it is a discovery or has an open " \
       'sub-issue of its own, as if it were open' do
      discovery = blocked_node(31, labels: ['discovery'], by: untrusted.first).merge('state' => 'CLOSED')
      nodes = { discovery => 'waiting_discovery',
                with_own_sub_issues(closed(by: untrusted.first), ['OPEN']) => 'sub_issue_open' }

      nodes.each do |node, reason|
        in_both_modes(with_sub_issues(node, ledger: unverified_ledger), items: 'L1,#31').each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([[], [closed_held.first, held('#31', reason)]])
        end
      end
    end

    it "closes the issue past a trusted author's discovery, or one with an open sub-issue of its own" do
      discovery = blocked_node(31, labels: ['discovery'], open: 1).merge('state' => 'CLOSED')

      [discovery, with_own_sub_issues(closed, ['OPEN'])].each do |node|
        in_both_modes(with_sub_issues(node)).each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([['Closes #24'], []])
        end
      end
    end

    it 'gives the issue both reasons beside an open one' do
      response = with_sub_issues(closed(by: untrusted.first), sub_issue_node(32))

      in_both_modes(response).each do |output|
        expect(output['held']).to eq([held('#24', 'sub_issue_open', 'sub_issue_closed_author_untrusted'),
                                      closed_held.last, held('#32', 'not_in_ledger')])
      end
    end

    it "holds an untrusted author's beside a ledger line it cannot place, and passes over a trusted author's" do
      ledger = "- [x] #31 Closed\n[ ] **L2 No list marker.**\n"
      reasons = [closed(by: untrusted.first), closed].map do |node|
        closes(with_sub_issues(node, ledger: ledger), boxes: '1,2,3').last['held']
      end

      expect(reasons).to eq([[held('#24', 'boxes_ambiguous', 'sub_issue_closed_author_untrusted'),
                              held('#31', 'boxes_ambiguous')], [held('#24', 'boxes_ambiguous')]])
    end
  end

  describe "this repository's sub-issues that wait to be built" do
    let(:waits) { blocked_node(31, open: 1) }

    def waiting_held(*reasons)
      [{ 'reference' => '#24', 'reasons' => ['sub_issue_open'] },
       { 'reference' => '#31', 'reasons' => reasons.empty? ? ['waiting_blocked'] : reasons }]
    end

    it 'closes neither it nor the issue, which it holds open, every box and item verified, its own included' do
      response = with_sub_issues(waits, ledger: "- [ ] **L1 One.**\n- [ ] #31 Waits\n")

      in_both_modes(response, items: 'L1,#31').each do |output|
        expect(output.values_at('closes_lines', 'close_by_hand', 'held')).to eq([[], [], waiting_held])
      end
    end

    it 'never closes one whose ledger box is ticked' do
      discovery = blocked_node(31, labels: ['discovery'])
      response = with_sub_issues(discovery, ledger: "- [ ] **L1 One.**\n- [x] #31 Waits\n")

      in_both_modes(response).each do |output|
        expect(output.values_at('closes_lines', 'held')).to eq([[], waiting_held('waiting_discovery')])
      end
    end

    it 'holds the issue open for one not in the ledger, whoever wrote it' do
      stranger = blocked_node(31, open: 1, by: authored_by('example-stranger', association: 'NONE'))

      [waits, stranger].each do |node|
        in_both_modes(with_sub_issues(node)).each do |output|
          expect(output.values_at('closes_lines', 'held')).to eq([[], waiting_held])
        end
      end
    end

    it 'closes one that does not wait as before, its blockers closed' do
      ready = blocked_node(31, states: ['CLOSED'], labels: ['project:hlr'])
      response = with_sub_issues(ready, ledger: "- [ ] **L1 One.**\n- [ ] #31 Ready\n")

      in_both_modes(response, items: 'L1,#31').each do |output|
        expect(output.values_at('closes_lines', 'held')).to eq([['Closes #31', 'Closes #24'], []])
      end
    end

    it 'adds no reason for one in another repository, which open_elsewhere holds the issue open for already' do
      response = with_sub_issues(blocked_node(5, upstream, labels: ['discovery'], open: 1))

      in_both_modes(response).each do |output|
        expect(output['held']).to eq([{ 'reference' => '#24', 'reasons' => ['open_elsewhere'] },
                                      { 'reference' => 'example-owner/upstream#5', 'reasons' => ['open_elsewhere'] }])
      end
    end

    it 'gives none to close by hand on a base other than the default branch, beside one that is ready' do
      ledger = "- [ ] **L1 One.**\n- [x] #31 Waits\n- [ ] #32 Ready\n"
      response = with_sub_issues(waits, sub_issue_node(32), ledger: ledger)

      in_both_modes(response, items: 'L1,#32', base: 'feat/20-parent').each do |output|
        expect(output.values_at('closes_lines', 'close_by_hand', 'held')).to eq([[], [32], waiting_held])
      end
    end

    it 'names why it waits beside a ledger line it cannot place' do
      response = with_sub_issues(waits, ledger: "- [x] #31 Waits\n[ ] **L2 No list marker.**\n")
      _exit_code, output = closes(response, boxes: '1,2,3')

      expect(output.values_at('closes_lines', 'held'))
        .to eq([[], [{ 'reference' => '#24', 'reasons' => %w[boxes_ambiguous sub_issue_open] },
                     { 'reference' => '#31', 'reasons' => %w[boxes_ambiguous waiting_blocked] }]])
    end
  end

  describe 'the base' do
    it 'gives the numbers to close by hand, and no Closes lines, for a base other than the default branch' do
      response = with_sub_issues(sub_issue_node(31), ledger: "- [ ] #31 Ours\n")
      _exit_code, output = closes(response, base: 'feat/20-parent', items: '#31', boxes: '1,2,3')

      expect(output.values_at('base', 'default_branch', 'base_is_default', 'closes_lines', 'close_by_hand'))
        .to eq(['feat/20-parent', 'master', false, [], [31, 24]])
    end
  end

  describe 'the Copilot signal' do
    let(:copilot) { copilot_signal }

    it "reports the base's, read here again, after what is held open and before session_only" do
      _exit_code, output = closes(base: 'feat/20-parent', boxes: '1,2,3')

      expect(output.keys).to eq(%w[status base default_branch base_is_default closes_lines close_by_hand criteria held
                                   copilot_review ci draft_default session_only])
      expect(output['copilot_review']).to eq('ruleset' => true, 'instructions' => true, 'signal' => true)
    end
  end

  describe 'CI' do
    it "reports the base's, read here again, naming the pull request it read" do
      _exit_code, output = closes(base: 'feat/20-parent', boxes: '1,2,3')

      expect(output['ci']).to eq('present' => false, 'pull_request' => 47)
    end
  end

  describe 'the draft default' do
    { [true, true] => true, [true, false] => false, [false, true] => false, [false, false] => false }
      .each do |(signal, checks), draft|
        context "with the Copilot signal #{signal ? 'present' : 'absent'} and CI #{checks ? 'present' : 'absent'}" do
          let(:copilot) { signal ? copilot_signal : {} }
          let(:ci) { { response: ci_response([ci_node(48, '2026-11-30T09:00:00Z', checks: (2 if checks))]) } }

          it "is #{draft}" do
            output = closes(boxes: '1,2,3').last

            expect(output.values_at('draft_default', 'closes_lines')).to eq([draft, ['Closes #24']])
            expect([output['copilot_review']['signal'], output['ci']['present']]).to eq([signal, checks])
          end
        end
      end
  end

  describe 'boxes it cannot place' do
    let(:held_open) { [{ 'reference' => '#24', 'reasons' => ['boxes_changed'] }] }

    it 'goes on past an edit elsewhere in the body, or a box ticked since facts counted them' do
      edits = ["#{body}\nA note added meanwhile.\n", body.sub('- [ ] Two', '- [x] Two')]

      edits.each do |edited|
        expect(closes_after(edited).last['closes_lines']).to eq(['Closes #24'])
      end
    end

    it 'holds the issue open, closing nothing, once its boxes are reordered or edited, every one verified' do
      edits = [body.sub("- [ ] One\n  - [ ] a detail\n", "- [ ] a detail\n- [ ] One\n"), body.sub('Two', 'Two, edited')]

      edits.each do |edited|
        exit_code, output = closes_after(edited)

        expect([exit_code, output.values_at('status', 'closes_lines', 'held')])
          .to eq([0, ['proceed', [], held_open]])
      end
    end

    it 'holds the issue open, closing nothing, on a line of the body that reads like a box it cannot place' do
      exit_code, output = closes(body: "- [ ] One\n- [ ]Two\n", boxes: '1')

      expect([exit_code, output.values_at('closes_lines', 'held')])
        .to eq([0, [[], [{ 'reference' => '#24', 'reasons' => ['boxes_ambiguous'] }]]])
    end

    it "holds the issue and this repository's open sub-issues open on a ledger line it cannot place" do
      response = with_sub_issues(sub_issue_node(31), sub_issue_node(5, upstream),
                                 ledger: "- [ ] #31 Ours\n[ ] **L2 No list marker.**\n")
      exit_code, output = closes(response, items: '#31,L9', boxes: '1,2,3')

      expect([exit_code, output.values_at('closes_lines', 'held')])
        .to eq([0, [[], [{ 'reference' => '#24', 'reasons' => %w[boxes_ambiguous sub_issue_open open_elsewhere] },
                         { 'reference' => '#31', 'reasons' => ['boxes_ambiguous'] },
                         { 'reference' => 'example-owner/upstream#5', 'reasons' => ['open_elsewhere'] }]]])
    end

    it 'gives nothing to close by hand on a base other than the default branch' do
      edited = body.sub('Two', 'Two, edited')
      output = closes_after(edited, base: 'feat/20-parent').last

      expect(output.values_at('closes_lines', 'close_by_hand', 'held')).to eq([[], [], held_open])
    end
  end

  describe 'what it refuses' do
    let(:copilot) { nil }

    it 'stops, naming them, on ids or positions that match no box, or several' do
      response = record_response(ledger: "- [ ] **L1 One.**\n- [ ] **L1 Again.**\n- [ ] **L2 Two.**\n")
      exit_code, output = closes(response, items: 'L1,L2,L9', boxes: '2,4')

      expect([exit_code, output['reason'], output['missing']]).to eq([2, 'box_missing', ['L1', 'L9', 4]])
    end

    it 'stops when there is no ledger' do
      response = issue_response { |issue| issue['comments'] = connection([]) }
      expect_base
      expect_located(response)

      expect(record('closes', 'sgbett/dotfiles-claude#24', '--base', 'master').last['reason']).to eq('no_ledger')
    end
  end

  it 'takes no lock, as it writes nothing, so leaves no lock file behind' do
    expect(closes(boxes: '1,2,3').last['status']).to eq('proceed')
    expect(File).not_to exist(lock_directory)
  end
end
