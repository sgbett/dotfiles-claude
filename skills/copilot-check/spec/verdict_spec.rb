# frozen_string_literal: true

require_relative '../lib/copilot_check/promote_check'

# Phase 6's conditions as the verdict judges them, from facts already read.
RSpec.describe CopilotCheck::Verdict do
  let(:head) { '0203427ffa8add0c145fa78cdc2415511ffbdaa1' }
  let(:other) { '56b92d3c76c8d5f09feb05ca05af160e8838d8cf' }

  def rules(draft_flow: true, merge_is_owners_step: true)
    CopilotCheck::PromotionRules.new('draft_flow' => draft_flow, 'merge_is_owners_step' => merge_is_owners_step,
                                     'expected_failures' => [])
  end

  def pull_request(**fields)
    CopilotCheck::PullRequestQuery::PullRequest.new(
      state: 'OPEN', draft: true, cross_repository: false, head_owner: 'sgbett', head: head,
      mergeable: 'MERGEABLE', changed_files: 2, author: 'sgbett', auto_merge: false, viewer: 'sgbett', **fields
    )
  end

  def threads(commit: head, todo_threads: [], todo_reviews: [])
    latest = commit && CopilotCheck::Threads::LatestReview.new(submitted_at: '2026-11-12T20:23:51Z', comments: 0,
                                                               commit: commit)
    CopilotCheck::Threads::Result.new(latest_review: latest, todo_threads: todo_threads,
                                      todo_reviews: todo_reviews.map { |id| review(id) })
  end

  def review(id)
    CopilotCheck::TodoSelection::TodoReview.new(review_id: id, body: 'data')
  end

  def todo_thread
    CopilotCheck::TodoSelection::TodoThread.new(thread_id: 'PRRT_x', outdated: false, comment_id: 1, path: 'a.rb',
                                                line: 1, original_line: 1, original_commit: nil, body: 'data')
  end

  def files(paths: %w[skills/do/SKILL.md], complete: true)
    CopilotCheck::ChangedFiles::Result.new(paths: paths, complete: complete)
  end

  def check(bucket, documented: nil)
    CopilotCheck::Checks::Check.new(name: 'test', bucket: bucket, link: '', documented: documented)
  end

  def facts(**overrides)
    CopilotCheck::Verdict::Facts.new(rules: rules, started_as_draft: true, chained: false, outcome: 'converged',
                                     pull_request: pull_request, mergeable: 'MERGEABLE', local_head: head,
                                     threads: threads, reviews_without_findings: [], reviews_read: [], files: files,
                                     protection: CopilotCheck::ProtectedPaths.new, checks: [check('pass')],
                                     **overrides)
  end

  def verdict(**overrides)
    described_class.new(facts(**overrides))
  end

  # One way each condition fails, alone, by its reason.
  failing_alone = {
    not_open: -> { { pull_request: pull_request(state: 'MERGED') } },
    not_a_draft: -> { { pull_request: pull_request(draft: false) } },
    no_draft_flow: -> { { rules: rules(draft_flow: false) } },
    merge_not_owners_step: -> { { rules: rules(merge_is_owners_step: false) } },
    not_draft_at_start: -> { { started_as_draft: false } },
    rules_sources_changed: -> { { rules_sources_changed: true } },
    not_converged: -> { { outcome: 'halted' } },
    local_head_differs: -> { { local_head: other } },
    copilot_not_on_head: -> { { threads: threads(commit: other) } },
    todo_threads: -> { { threads: threads(todo_threads: [todo_thread]) } },
    unanswered_reviews: -> { { threads: threads(todo_reviews: [7]) } },
    review_bodies_unread: -> { { threads: threads(todo_reviews: [7]), reviews_without_findings: [7] } },
    not_viewers_own: -> { { pull_request: pull_request(author: 'example-stranger') } },
    from_fork: -> { { pull_request: pull_request(cross_repository: true, head_owner: 'example-stranger') } },
    files_unlisted: -> { { files: files(complete: false) } },
    protected_paths_changed: -> { { files: files(paths: %w[skills/do/SKILL.md CLAUDE.md]) } },
    import_graph_incomplete: -> { { unfollowed_imports: [{ case: 'submodule', path: 'vendor/tool' }] } },
    no_checks: -> { { checks: [] } },
    checks_pending: -> { { checks: [check('pass'), check('pending')] } },
    checks_cancelled: -> { { checks: [check('cancel')] } },
    undocumented_failures: -> { { checks: [check('fail', documented: false)] } },
    not_mergeable: -> { { mergeable: 'UNKNOWN' } },
    auto_merge_on: -> { { pull_request: pull_request(auto_merge: true) } }
  }

  it 'promotes when every condition holds' do
    expect([verdict.verdict, verdict.reasons]).to eq(['PROMOTE', []])
  end

  it 'has a case below for every reason it can hold for' do
    expect(failing_alone.keys).to eq(CopilotCheck::Reasons::HOLD)
  end

  failing_alone.each do |reason, overrides|
    it "holds for #{reason} alone when only that condition fails" do
      expect([verdict(**instance_exec(&overrides)).verdict, verdict(**instance_exec(&overrides)).reasons])
        .to eq(['HOLD', [reason]])
    end
  end

  it 'lists every failing condition, in Phase 6 order, when several fail together' do
    combined = {
      pull_request: pull_request(state: 'MERGED', draft: false, author: 'example-stranger', cross_repository: true,
                                 head_owner: 'example-stranger', auto_merge: true),
      rules: rules(draft_flow: false, merge_is_owners_step: false), started_as_draft: false, outcome: 'stop',
      local_head: other, threads: threads(commit: other, todo_threads: [todo_thread], todo_reviews: [7, 8]),
      reviews_without_findings: [8],
      files: files(paths: %w[.github/workflows/ci.yml], complete: false), mergeable: 'CONFLICTING',
      unfollowed_imports: [{ case: 'tree_truncated' }], rules_sources_changed: true,
      checks: [check('pending'), check('cancel'), check('fail', documented: false)]
    }

    expect(verdict(**combined).reasons).to eq(CopilotCheck::Reasons::HOLD - [:no_checks])
    expect(verdict(**combined, checks: []).reasons)
      .to eq(CopilotCheck::Reasons::HOLD - %i[checks_pending checks_cancelled undocumented_failures])
  end

  describe 'a run /do chained' do
    let(:silent) { rules(draft_flow: false, merge_is_owners_step: false) }

    it "counts as a draft flow and as merging being the owner's step where the rules say neither" do
      expect(verdict(rules: silent, chained: true).reasons).to eq([])
      expect(verdict(rules: silent).reasons).to eq(%i[no_draft_flow merge_not_owners_step])
    end

    it 'stands in for nothing else' do
      chained = { rules: silent, chained: true }

      expect(verdict(**chained, started_as_draft: false).reasons).to eq([:not_draft_at_start])
      expect(verdict(**chained, pull_request: pull_request(draft: false)).reasons).to eq([:not_a_draft])
      expect(verdict(**chained, outcome: 'halted').reasons).to eq([:not_converged])
    end
  end

  it 'holds a pull request that opened ready for that alone when /do chained the run, a documented failure ' \
     'adding nothing' do
    opened_ready = { rules: rules(draft_flow: false, merge_is_owners_step: false), chained: true,
                     started_as_draft: false, pull_request: pull_request(draft: false),
                     checks: [check('fail', documented: true)] }

    expect(verdict(**opened_ready).reasons).to eq(%i[not_a_draft not_draft_at_start])
  end

  it 'holds for every outcome but converged' do
    %w[halted timeout stop push-failed].each do |outcome|
      expect(verdict(outcome: outcome).reasons).to eq([:not_converged]), outcome
    end
  end

  it "holds when Copilot hasn't reviewed the pull request at all" do
    expect(verdict(threads: threads(commit: nil)).reasons).to eq([:copilot_not_on_head])
  end

  it "counts a fork the viewer owns as theirs, whatever the case of the owner's login, and no other fork" do
    reasons_for = ->(owner) { verdict(pull_request: pull_request(cross_repository: true, head_owner: owner)).reasons }

    expect(%w[sgbett SGBett].map(&reasons_for)).to eq([[], []])
    expect([reasons_for.call('example-stranger'), reasons_for.call(nil)]).to eq([[:from_fork], [:from_fork]])
  end

  it 'holds for a deleted author, whom nobody is, and for a conflicting merge' do
    expect(verdict(pull_request: pull_request(author: nil)).reasons).to eq([:not_viewers_own])
    expect(verdict(mergeable: 'CONFLICTING').reasons).to eq([:not_mergeable])
  end

  it 'passes the to-do reviews the run found no finding in and whose body files it read, and only those' do
    reviewed = threads(todo_reviews: [7, 8])

    expect(verdict(threads: reviewed, reviews_without_findings: [7, 8], reviews_read: [7, 8]).verdict).to eq('PROMOTE')
    expect(verdict(threads: reviewed, reviews_without_findings: [7, 9], reviews_read: [7, 9]).reasons)
      .to eq([:unanswered_reviews])
  end

  it 'holds a review the run gave as free of findings whose body file it read is not its body now' do
    unread = verdict(threads: threads(todo_reviews: [7, 8]), reviews_without_findings: [7, 8], reviews_read: [7])

    expect([unread.reasons, unread.unread_reviews]).to eq([[:review_bodies_unread], [8]])
  end

  it 'passes a failure the rules document, and checks that passed or were skipped' do
    expect(verdict(checks: [check('fail', documented: true), check('skipping'), check('pass')]).verdict)
      .to eq('PROMOTE')
  end
end
