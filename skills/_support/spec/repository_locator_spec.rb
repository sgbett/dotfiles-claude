# frozen_string_literal: true

# What any skill's locator shares; /do's issue_locator_spec.rb covers the
# origins and hosts it refuses, through Do::IssueLocator.
RSpec.describe SkillSupport::RepositoryLocator do
  subject(:locator) { described_class.new(fake_runner, reasons: reasons) }

  let(:origin) { 'https://github.com/example-owner/old-name.git' }
  # Words the stop and the ask as a skill's Reasons does.
  let(:reasons) do
    Module.new do
      def self.stop(reason, **fields)
        SkillSupport::Outcome.stop(reason, "#{reason}, in the skill's words", **fields)
      end

      def self.ask(reason)
        { reason: reason, message: "#{reason}, in the skill's words" }
      end
    end
  end

  def expect_origin
    fake_runner.expect_call(%w[git remote get-url origin], stdout: "#{origin}\n")
  end

  it "yields the host and repository gh resolves origin to, and returns the block's answer, checking the host once" do
    expect_origin
    expect_gh_login
    fake_runner.expect_call(['gh', 'repo', 'view', origin, '--json', 'nameWithOwner,url'],
                            stdout: '{"nameWithOwner":"example-owner/new-name",' \
                                    '"url":"https://github.com/example-owner/new-name"}')

    expect(locator.through_origin { |host, repository| [host, repository] })
      .to eq(%w[github.com example-owner/new-name])
    expect(locator.on_logged_in_host('github.com') { :yielded }).to eq(:yielded)
  end

  it "asks in the skill's words when there is no origin" do
    fake_runner.expect_call(%w[git remote get-url origin], exit_status: 2)

    expect(locator.through_origin { raise 'yielded' }.to_h)
      .to eq('status' => 'ask', 'asks' => [{ 'reason' => 'no_origin',
                                             'message' => "no_origin, in the skill's words" }])
  end

  it "stops in the skill's words on a host gh isn't logged in to, through origin or named, asking it nothing more" do
    expect_origin
    expect_gh_login(logged_in: false)
    stop = { 'status' => 'stop', 'reason' => 'host_not_logged_in',
             'message' => "host_not_logged_in, in the skill's words", 'host' => 'github.com' }

    expect(locator.through_origin { raise 'yielded' }.to_h).to eq(stop)
    expect(locator.on_logged_in_host('github.com') { raise 'yielded' }.to_h).to eq(stop)
  end
end
