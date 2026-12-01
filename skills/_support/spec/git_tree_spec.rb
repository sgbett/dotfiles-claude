# frozen_string_literal: true

RSpec.describe SkillSupport::GitTree do
  subject(:tree) { described_class.new(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner), 'example-owner/x') }

  let(:entries) do
    [{ 'path' => 'docs', 'mode' => '040000', 'type' => 'tree', 'sha' => 'd' * 40 },
     { 'path' => 'docs/a.md', 'mode' => '100644', 'type' => 'blob', 'sha' => 'a' * 40 },
     { 'path' => 'link', 'mode' => '120000', 'type' => 'blob', 'sha' => 'b' * 40 },
     { 'path' => 'vendor', 'mode' => '160000', 'type' => 'commit', 'sha' => 'c' * 40 }]
  end

  def expect_listing(reference, answer, recursive: false)
    fake_runner.expect_call(['gh', 'api', '--hostname', 'github.com', '-X', 'GET',
                             "repos/example-owner/x/git/trees/#{reference}", *(%w[-f recursive=1] if recursive)],
                            stdout: JSON.generate(answer))
  end

  it 'lists a tree, every level of it when asked, each entry a TreeEntry' do
    expect_listing('master', { 'tree' => entries.first(1), 'truncated' => false })
    expect_listing('e' * 40, { 'tree' => entries, 'truncated' => false }, recursive: true)

    expect([tree.entries('master'), tree.entries('e' * 40, recursive: true)]).to eq([entries.first(1), entries])
    kinds = entries.map { |entry| %i[directory? file? link? submodule?].select { SkillSupport::TreeEntry.send(_1, entry) } }
    expect(kinds).to eq([%i[directory?], %i[file?], %i[file? link?], %i[submodule?]])
  end

  it 'gives nil for a listing GitHub cut off, and fails on one that is not a list of entries' do
    expect_listing('master', { 'tree' => entries, 'truncated' => true })
    expect_listing('master', { 'tree' => [{ 'path' => 'x' }], 'truncated' => false })

    expect(tree.entries('master')).to be_nil
    expect { tree.entries('master') }.to raise_error(SkillSupport::UnexpectedResponse)
  end
end
