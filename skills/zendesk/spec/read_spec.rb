# frozen_string_literal: true

require_relative 'support/fake_zendesk'
require_relative 'support/installed_skill'

RSpec.describe 'skills/zendesk/bin/read' do
  include_context 'with the zendesk skill installed'

  let(:script) { File.join(repository_root, 'skills', 'zendesk', 'bin', 'read') }

  def read_ticket(*field_values)
    custom_fields = field_values.map.with_index(1) { |value, id| { id: id, value: value } }
    zendesk = Zendesk::Testing::FakeZendesk.new(sandbox, ticket: { id: 1, custom_fields: custom_fields })
    output, status = Open3.capture2e(zendesk.environment.merge('HOME' => home), script, '1')
    expect(status.exitstatus).to eq(0), output
    output
  end

  it 'prints each custom field on its own line' do
    expect(read_ticket('one', nil, 'three')).to include("Custom Fields:\n  Field 1: one\n  Field 3: three\n")
  end

  # Whoever sends a ticket can choose what its fields hold.
  ['\033[2J', '\e[2J', '\x1b[2J', 'C:\new\table', 'cut \c short', '$(touch injected)'].each do |value|
    it "prints a field holding #{value} as it is written" do
      expect(read_ticket(value, 'last')).to include("  Field 1: #{value}\n  Field 2: last\n")
      expect(File).not_to exist('injected')
    end
  end
end
