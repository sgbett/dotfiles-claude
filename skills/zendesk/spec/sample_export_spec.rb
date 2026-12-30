# frozen_string_literal: true

RSpec.describe 'skills/zendesk/bin/sample-export' do
  let(:script) { File.join(repository_root, 'skills', 'zendesk', 'bin', 'sample-export') }
  let(:no_credentials) { %w[ZENDESK_SUBDOMAIN ZENDESK_CLIENT_ID ZENDESK_CLIENT_SECRET].to_h { |name| [name, nil] } }

  # The script loads its library from ~/.claude, so HOME holds a link to this
  # checkout's copy. With no credentials it stops before making a request.
  let(:home) do
    sandbox.path('home').tap do |path|
      skills = File.join(path, '.claude', 'skills')
      FileUtils.mkdir_p(skills)
      FileUtils.ln_s(File.join(repository_root, 'skills', 'zendesk'), skills)
    end
  end

  def run_with_limit(*limit)
    Open3.capture2e(no_credentials.merge('HOME' => home), script, '--limit', *limit)
  end

  # bash evaluates LIMIT as arithmetic, where a subscript can run a command.
  ['x[$(touch injected)]', '1+1', '-5', '0', '010', '5 ', "5\n6", 'ten', ''].each do |limit|
    it "refuses a limit of #{limit.inspect}" do
      output, status = run_with_limit(limit)

      expect(status.exitstatus).to eq(1)
      expect(output).to include('--limit requires a whole number')
      expect(File).not_to exist('injected')
    end
  end

  it 'refuses a limit with no value' do
    output, = run_with_limit

    expect(output).to include('--limit requires a whole number')
  end

  it 'accepts a whole number' do
    output, = run_with_limit('50')

    expect(output).to include('Missing required environment variables')
  end
end
