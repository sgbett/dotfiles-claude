# frozen_string_literal: true

# /repo-consistency describes this comparison too, but it runs only when
# asked, and three skills went months without an entry (#65).
RSpec.describe 'SKILLS.md' do
  root = SkillSupport::Testing::Helpers::REPOSITORY_ROOT

  # A vendored skill is a symlink into vendor/, which a fresh checkout or a
  # worktree lacks, so the link alone counts as the skill.
  let(:skills) do
    Dir[File.join(root, 'skills', '*')].select do |path|
      File.file?(File.join(path, 'SKILL.md')) || (File.symlink?(path) && File.extname(path).empty?)
    end
  end

  let(:entries) { File.read(File.join(root, 'SKILLS.md'), encoding: 'UTF-8').scan(%r{^### `/([^`\s]+)`}).flatten }

  it 'has one entry for each skill, and none for a skill that is gone' do
    expect(entries).to match_array(skills.map { |path| File.basename(path) })
  end
end
