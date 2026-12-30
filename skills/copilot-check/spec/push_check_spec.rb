# frozen_string_literal: true

require_relative 'support/script_calls'

RSpec.describe CopilotCheck::PushCheck do
  include CopilotCheck::Testing::ScriptCalls

  # Runs `rereview push-check` on #18 as recorded, with +fields+ changed.
  def push_check(**fields)
    expect_repo_view
    expect_pr_view(response: pr_view_response(**fields))
    outcome = CopilotCheck::Rereview.call(['push-check', '--pr', '18'], runner: fake_runner)
    [outcome.exit_code, JSON.parse(outcome.to_json)]
  end

  it 'proceeds on an open pull request without auto-merge, a draft or not' do
    [true, false].each do |draft|
      expect(push_check(state: 'OPEN', isDraft: draft))
        .to eq([0, { 'status' => 'proceed',
                     'pull_request' => { 'number' => 18, 'state' => 'OPEN', 'auto_merge' => false } }])
    end
  end

  it 'stops on auto-merge turned on since the run began' do
    exit_code, output = push_check(state: 'OPEN', autoMergeRequest: { 'mergeMethod' => 'MERGE' })

    expect([exit_code, output.values_at('status', 'reason', 'message', 'pull_request')])
      .to eq([2, ['stop', 'push_unsafe', CopilotCheck::Reasons::MESSAGES[:push_unsafe],
                  { 'number' => 18, 'state' => 'OPEN', 'auto_merge' => true }]])
  end

  it 'stops on a pull request auto-merge has already merged, which reads as off again, and on a closed one' do
    %w[MERGED CLOSED].each do |state|
      exit_code, output = push_check(state: state)

      expect([exit_code, output.values_at('reason', 'pull_request')])
        .to eq([2, ['push_unsafe', { 'number' => 18, 'state' => state, 'auto_merge' => false }]]), state
    end
  end

  it "fails as a tool when gh can't read the pull request, rather than letting the push through" do
    expect_repo_view
    expect_pr_view(exit_status: 1, stderr: "gh: Bad Gateway (HTTP 502)\n")

    expect { CopilotCheck::Rereview.call(['push-check', '--pr', '18'], runner: fake_runner) }
      .to raise_error(SkillSupport::GhError)
  end
end

RSpec.describe 'skills/copilot-check/bin/rereview push-check' do
  include CopilotCheck::Testing::ScriptCalls

  it 'stops on #18 as recorded, merged, under a reason of its own enum, through gh alone' do
    shim = install_gh_shim([repo_view_entry,
                            { args: pr_view_call.drop(1), stdout_file: fixture_path('pr-view/pull-request-18.json') }])
    exit_code, output, stderr = run_script('rereview', 'push-check', '--pr', '18')

    expect([exit_code, stderr, shim.unmatched_calls, output['reason']]).to eq([2, '', [], 'push_unsafe'])
  end
end
