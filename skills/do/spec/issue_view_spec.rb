# frozen_string_literal: true

require_relative '../lib/do/issue_query'
require_relative '../lib/do/issue_view'
require_relative 'support/issue_responses'

RSpec.describe Do::IssueView do
  include Do::Testing::IssueResponses

  let(:stranger) { authored_by('example-stranger', association: 'NONE') }

  # The view of the recorded issue with sub-issues +nodes+ and, if given,
  # a parent.
  def view(*nodes, parent: nil)
    expect_issue_query(issue_response do |issue|
      issue['subIssues'] = connection(nodes)
      issue['parent'] = parent
    end)
    described_class.new(Do::IssueQuery.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner))
                                      .fetch(recorded_repository, 24))
  end

  describe '#discovery_above' do
    let(:parent) { issue_node(20, recorded_repository) }
    let(:discovery) { issue_node(20, recorded_repository, labels: ['discovery']) }

    def number_above(parent)
      view(parent: parent).discovery_above&.number
    end

    it 'is the nearest issue above labelled discovery, in any case, whatever its state, the parent first' do
      above = [ancestor_node(12), ancestor_node(11, labels: %w[project:hlr Discovery]),
               ancestor_node(10, labels: ['discovery'])]

      expect([beneath(parent, *above), beneath(discovery, *above), discovery.merge('state' => 'CLOSED')]
               .map { |node| number_above(node) }).to eq([11, 20, 20])
    end

    it 'is nil with no parent, and when none is labelled so' do
      expect([nil, parent, beneath(parent, ancestor_node(11, labels: ['discovery-done']))]
               .map { |node| number_above(node) }).to all(be_nil)
    end

    it 'leaves parent_discovery? about the parent alone' do
      nodes = [beneath(parent, ancestor_node(11, labels: ['discovery'])), discovery]

      expect(nodes.map { |node| view(parent: node).parent_discovery? }).to eq([false, true])
    end
  end

  describe '#settled?' do
    it 'reads a sub-issue here as settled once it is closed, unless its author is untrusted or a deleted account' do
      authors = [viewer_authored, authored_by('example-member', association: 'MEMBER'), stranger, authored_by(nil)]
      nodes = authors.map { |by| blocked_node(31, by: by) }

      [['OPEN', [false, false, false, false]], ['CLOSED', [true, true, false, false]]].each do |state, settled|
        issue_view = view(*nodes.map { |node| node.merge('state' => state) })

        expect(issue_view.query.sub_issues.map { |sub_issue| issue_view.settled?(sub_issue) }).to eq(settled), state
      end
    end
  end

  describe '#waiting' do
    let(:upstream) { 'example-owner/upstream' }

    it 'reads a sub-issue here as waiting while it is labelled discovery, in any case, or has an open blocker' do
      cases = { {} => [],
                { labels: %w[project:hlr discovery] } => [:waiting_discovery],
                { labels: ['Discovery'] } => [:waiting_discovery],
                { open: 1 } => [:waiting_blocked],
                { states: %w[CLOSED OPEN] } => [:waiting_blocked],
                { labels: ['discovery'], open: 2 } => %i[waiting_discovery waiting_blocked] }

      cases.each do |options, reasons|
        issue_view = view(blocked_node(31, **options))

        expect(issue_view.waiting(issue_view.query.sub_issues.first)).to eq(reasons), options.inspect
      end
    end

    it 'never reads a settled one as waiting, nor one whose only blockers are closed' do
      closed = blocked_node(31, labels: ['discovery'], open: 1).merge('state' => 'CLOSED')
      unblocked = blocked_node(32, states: ['CLOSED'])
      issue_view = view(closed, unblocked)

      expect(issue_view.query.sub_issues.map { |sub_issue| issue_view.waiting(sub_issue) }).to eq([[], []])
    end

    it "still reads one closed but not settled, an untrusted author's or a deleted account's, as waiting" do
      nodes = [stranger, authored_by(nil)].map do |by|
        blocked_node(31, labels: ['discovery'], open: 1, by: by).merge('state' => 'CLOSED')
      end
      issue_view = view(*nodes)

      expect(issue_view.query.sub_issues.map { |sub_issue| issue_view.waiting(sub_issue) })
        .to all(eq(%i[waiting_discovery waiting_blocked]))
    end

    it 'never reads one in another repository as waiting, as it is never built here' do
      issue_view = view(issue_node(5, upstream, labels: ['discovery']), blocked_node(6, upstream, open: 1))

      expect(issue_view.query.sub_issues.map { |sub_issue| issue_view.waiting(sub_issue) }).to eq([[], []])
    end

    it "refuses the issue's record or its parent's, which carry their labels but no blocker count of their own" do
      issue_view = view(parent: issue_node(20, recorded_repository, labels: ['discovery']))

      records = [issue_view.query.issue, issue_view.query.parent]

      expect(records.map { |record| record.to_h.values_at(:labels, :open_blockers) })
        .to eq([[['project:hlr'], nil], [['discovery'], nil]])
      records.each do |record|
        expect { issue_view.waiting(record) }.to raise_error(ArgumentError)
      end
    end
  end

  describe '#open_sub_issues?' do
    it 'reads whether a sub-issue has an open sub-issue of its own, refusing the issue or its parent' do
      issue_view = view(with_own_sub_issues(blocked_node(31), %w[CLOSED OPEN]),
                        with_own_sub_issues(blocked_node(32), ['CLOSED']), blocked_node(33),
                        parent: issue_node(20, recorded_repository))

      expect(issue_view.query.sub_issues.map { |sub_issue| issue_view.open_sub_issues?(sub_issue) })
        .to eq([true, false, false])
      [issue_view.query.issue, issue_view.query.parent].each do |record|
        expect { issue_view.open_sub_issues?(record) }.to raise_error(ArgumentError)
      end
    end
  end
end
