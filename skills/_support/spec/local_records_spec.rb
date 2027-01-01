# frozen_string_literal: true

RSpec.describe SkillSupport::LocalRecords do
  let(:common_directory) { File.join(sandbox.work_directory, '.git') }

  def path(suffix, common_directory: self.common_directory, key: 'example-key')
    described_class.new(common_directory, directory: 'example-skill', key: key).path(suffix)
  end

  it "puts each purpose's file in the skill's own directory, inside the git directory's real path" do
    File.symlink(common_directory, sandbox.path('link'))

    expect([path('-gate.md'), path('.lock', common_directory: sandbox.path('link'))])
      .to eq(%w[example-key-gate.md example-key.lock]
               .map { |name| File.join(File.realpath(common_directory), 'example-skill', name) })
  end

  it 'refuses a key that could lead out of that directory, or that names nothing' do
    ['../config', 'deeper/key', 'deeper/../key', '..', "key\n", '', nil].each do |key|
      expect { path('', key: key) }
        .to raise_error(SkillSupport::UnsafePrivatePath, "#{key.inspect} can't name a file"), key.inspect
    end
  end
end
