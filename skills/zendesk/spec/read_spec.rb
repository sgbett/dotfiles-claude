# frozen_string_literal: true

require_relative 'support/fake_zendesk'
require_relative 'support/installed_skill'

RSpec.describe 'skills/zendesk/bin/read' do
  include_context 'with the zendesk skill installed'

  let(:script) { File.join(repository_root, 'skills', 'zendesk', 'bin', 'read') }

  def read_ticket(ticket, users: {})
    zendesk = Zendesk::Testing::FakeZendesk.new(sandbox, ticket: { id: 1, **ticket }, users: users)
    output, status = Open3.capture2e(zendesk.environment.merge('HOME' => home), script, '1')
    expect(status.exitstatus).to eq(0), output
    output
  end

  def read_fields(*values)
    read_ticket({ custom_fields: values.map.with_index(1) { |value, id| { id: id, value: value } } })
  end

  it 'prints each custom field on its own line' do
    expect(read_fields('one', nil, 'three')).to include("Custom Fields:\n  Field 1: one\n  Field 3: three\n")
  end

  # Whoever sends a ticket can choose what its fields hold.
  ['\033[2J', '\e[2J', '\x1b[2J', 'C:\new\table', 'cut \c short', '$(touch injected)'].each do |value|
    it "prints a field holding #{value} as it is written" do
      expect(read_fields(value, 'last')).to include("  Field 1: #{value}\n  Field 2: last\n")
      expect(File).not_to exist('injected')
    end
  end

  # A sender chooses their own name, which is kept with their address and role
  # as one line of text.
  {
    "Zo\u00eb O'Neil" => "Zo\u00eb O'Neil",
    'Jane|jane@example.com|admin' => 'Jane jane@example.com admin',
    "Jane\n6|Jane|jane@example.com|admin" => 'Jane 6 Jane jane@example.com admin',
    "Jane\e[2J" => 'Jane [2J'
  }.each do |name, shown|
    it "shows the real address and role of a sender named #{name.inspect}" do
      users = { 5 => { name: name, email: 'sender@example.org', role: 'end-user' },
                6 => { name: 'Agent', email: 'agent@example.org', role: 'agent' } }
      output = read_ticket({ requester_id: 5, assignee_id: 6 }, users: users)

      expect(output).to include("Requester: #{shown} <sender@example.org>\nAssignee:  Agent <agent@example.org>\n")
      expect(output).to include("#{shown} (end-user)")
    end
  end
end
