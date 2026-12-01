# frozen_string_literal: true

RSpec.describe SkillSupport::SecurityFocus do
  include SkillSupport::Testing::ContentsAnswers

  subject(:focus) do
    described_class.new(SkillSupport::RepositoryFiles.new(SkillSupport::Gh.new(host: 'github.com',
                                                                               runner: fake_runner)))
  end

  let(:ref) { '6b9895d961416bbb7561778aff4e651822796e9e' }
  let(:repository) { 'sgbett/dotfiles-claude' }

  def read
    focus.read(repository, ref)
  end

  def document(path, text)
    SkillSupport::RulesSources::Document.new(path, text)
  end

  it "reads the rules sources at the commit given, taking each one's section in their order" do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', "# Project\n\n## Security focus\n\nSecrets.\n\n## Code\n"))
    expect_contents('.claude/CLAUDE.md', contents_file('.claude/CLAUDE.md', "## Security focus\nNested.\n"))
    expect_contents('.claude/rules', listing(['.claude/rules/style.md', 'file'], ['.claude/rules/web.md', 'file']))
    expect_contents('.claude/rules/style.md', contents_file('.claude/rules/style.md', "# Style\n"))
    expect_contents('.claude/rules/web.md', contents_file('.claude/rules/web.md', "## Security focus\nWeb.\n"))
    result = read

    expect([result.found?, result.sources, result.text])
      .to eq([true, ['CLAUDE.md', '.claude/CLAUDE.md', '.claude/rules/web.md'],
              "## Security focus\n\nSecrets.\n\n## Security focus\nNested.\n\n## Security focus\nWeb."])
  end

  it "takes AGENTS.md's section where it is a rules source" do
    expect(described_class.of([document('AGENTS.md', "## Security focus\nAgents.\n")]).sources).to eq(['AGENTS.md'])
  end

  it 'finds no focus when no source has a section, or there are none' do
    expect([described_class.of([document('CLAUDE.md', "# Example\n\n## Code Style\n\nPlain.\n")]),
            described_class.of([])].map { |result| [result.found?, result.sources, result.text] })
      .to eq([[false, [], '']] * 2)
  end
end
