# frozen_string_literal: true

require_relative 'support/fake_zendesk'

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

  describe '--validate' do
    let(:content_url) { 'https://example.zendesk.com/attachments/1' }

    def validate(file_name, content_url: self.content_url, **options)
      attachment = { id: 1, file_name: file_name, content_url: content_url }
      zendesk = Zendesk::Testing::FakeZendesk.new(sandbox, attachments: [attachment], **options)
      output, status = Open3.capture2e(zendesk.environment.merge('HOME' => home), script,
                                       '--validate', '--output', 'export.json')
      expect(status.exitstatus).to eq(0), output
      [output, zendesk.other_addresses]
    end

    ['report.pdf', '', nil, 7].each do |file_name|
      it "checks the address of an attachment named #{file_name.inspect}" do
        _output, addresses = validate(file_name)

        expect(addresses).to eq([content_url])
      end
    end

    it 'checks nothing for an attachment without an address' do
      _output, addresses = validate('http://attacker.invalid/x', content_url: nil)

      expect(addresses).to be_empty
    end

    # Whoever sends a ticket chooses the names of its attachments.
    ['a|http://attacker.invalid/x?', "a\thttp://attacker.invalid/x?", "a\n2|b|http://attacker.invalid/x?",
     "a\n2\tb\thttp://attacker.invalid/x?", 'a\\thttp://attacker.invalid/x?', 'a\\n|b'].each do |file_name|
      it "checks no other address for one named #{file_name.inspect}" do
        _output, addresses = validate(file_name)

        expect(addresses).to eq([content_url])
      end
    end

    it "prints a name's letters but not its terminal codes" do
      output, = validate("r\u00e9sum\u00e9\e[2J.pdf", attachment_status: 404)

      expect(output).to include("Attachment \"r\u00e9sum\u00e9 [2J.pdf\" not accessible")
      expect(output).not_to include("\e[2J")
    end

    # The summary is printed with echo -e, which acts on written-out codes.
    it 'prints a written-out terminal code as it is written' do
      output, = validate('a\033[2J.pdf', attachment_status: 404)

      expect(output).to include('Attachment "a\033[2J.pdf" not accessible')
    end
  end
end
