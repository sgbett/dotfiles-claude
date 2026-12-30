# frozen_string_literal: true

require_relative 'support/fake_zendesk'

RSpec.describe 'skills/zendesk/lib/auth.sh' do
  let(:library) { File.join(repository_root, 'skills', 'zendesk', 'lib', 'auth.sh') }

  def mint_token(expires_in)
    zendesk = Zendesk::Testing::FakeZendesk.new(sandbox, expires_in: expires_in)
    token, = Open3.capture3(zendesk.environment, 'bash', '-c', 'source "$1"; _zendesk_access_token', 'bash', library)
    [token, zendesk.cached_expiry]
  end

  it 'caches the token until it expires' do
    token, expiry = mint_token(7200)

    expect(token).to eq("example-token\n")
    expect(expiry).to be_within(60).of(Time.now.to_i + 7200)
  end

  # bash evaluates the expiry as arithmetic, where a subscript can run a command.
  ['now[$(touch injected)]', '7200+1', '-5', 'soon', '08', 1.5].each do |expires_in|
    it "treats an expiry of #{expires_in.inspect} as already expired" do
      token, expiry = mint_token(expires_in)

      expect(token).to eq("example-token\n")
      expect(expiry).to be_within(60).of(Time.now.to_i)
      expect(File).not_to exist('injected')
    end
  end
end
