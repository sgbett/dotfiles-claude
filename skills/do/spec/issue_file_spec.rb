# frozen_string_literal: true

require_relative '../lib/do/issue_file'

RSpec.describe Do::IssueFile do
  let(:node_id) { 'I_kwDOExample' }
  let(:common_directory) { File.join(sandbox.work_directory, '.git') }

  it "is <git common dir>/do/<issue node id> and its purpose's suffix, the directory's real path" do
    directory = File.join(File.realpath(common_directory), 'do')

    expect([described_class::GATE, described_class::LOCK].map { |file| file.path(common_directory, node_id) })
      .to eq(["#{directory}/#{node_id}-gate.md", "#{directory}/#{node_id}.lock"])
  end

  it 'takes a legacy node id' do
    expect(File.basename(described_class::GATE.path(common_directory, 'MDU6SXNzdWUx=='))).to eq('MDU6SXNzdWUx==-gate.md')
  end

  it 'refuses a node id that could leave that directory' do
    ['../../config', '..', 'I_kw/../../x', "I_kw\n", '-I_kw', ''].each do |unsafe|
      expect { described_class::GATE.path(common_directory, unsafe) }
        .to raise_error(SkillSupport::InvalidIdentifier, 'invalid node_id'), unsafe.inspect
    end
  end
end
