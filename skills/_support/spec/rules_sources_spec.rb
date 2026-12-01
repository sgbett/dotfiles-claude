# frozen_string_literal: true

RSpec.describe SkillSupport::RulesSources do
  include SkillSupport::Testing::ContentsAnswers

  subject(:sources) do
    described_class.new(SkillSupport::RepositoryFiles.new(SkillSupport::Gh.new(host: 'github.com',
                                                                               runner: fake_runner)))
  end

  let(:ref) { '6b9895d961416bbb7561778aff4e651822796e9e' }
  let(:repository) { 'sgbett/dotfiles-claude' }

  def read
    sources.read(repository, ref).map { |document| [document.path, document.text] }
  end

  it 'reads CLAUDE.md and .claude/CLAUDE.md, then no AGENTS.md, as either is there' do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', "# Root\n"))
    expect_contents('.claude/CLAUDE.md', contents_file('.claude/CLAUDE.md', "# Nested\n"))
    expect_absent('.claude/rules')

    expect(read).to eq([['CLAUDE.md', "# Root\n"], ['.claude/CLAUDE.md', "# Nested\n"]])
  end

  it 'leaves AGENTS.md out where .claude/CLAUDE.md alone is there' do
    expect_absent('CLAUDE.md')
    expect_contents('.claude/CLAUDE.md', contents_file('.claude/CLAUDE.md', "# Nested\n"))
    expect_absent('.claude/rules')

    expect(read).to eq([['.claude/CLAUDE.md', "# Nested\n"]])
  end

  it 'leaves AGENTS.md out, and CLAUDE.local.md too, where a committed CLAUDE.local.md is the only memory' do
    expect_absent('CLAUDE.md', '.claude/CLAUDE.md')
    expect_contents('CLAUDE.local.md', contents_file('CLAUDE.local.md', "# Mine\n"))
    expect_absent('.claude/rules')

    expect(read).to eq([])
  end

  context 'on twbs/bootstrap as recorded, which has AGENTS.md but no CLAUDE.md' do
    let(:repository) { 'twbs/bootstrap' }
    let(:ref) { 'ace67b724759f376250f6ac0a64c7b386a27f86f' }

    it 'reads AGENTS.md, the base having no CLAUDE.md, .claude/CLAUDE.md or CLAUDE.local.md' do
      expect_absent('CLAUDE.md', '.claude/CLAUDE.md', 'CLAUDE.local.md')
      fake_runner.expect_call(contents_call('AGENTS.md'), stdout: fixture('contents/bootstrap-agents-md.json'))
      expect_absent('.claude/AGENTS.md', '.claude/rules')
      documents = read

      expect([documents.map(&:first), documents.first.last.lines.first]).to eq([['AGENTS.md'], "# AGENTS.md\n"])
    end
  end

  it 'reads .claude/AGENTS.md beside AGENTS.md, in that order, where neither memory file is there' do
    expect_absent('CLAUDE.md', '.claude/CLAUDE.md', 'CLAUDE.local.md')
    expect_contents('AGENTS.md', contents_file('AGENTS.md', "# Root agents\n"))
    expect_contents('.claude/AGENTS.md', contents_file('.claude/AGENTS.md', "# Nested agents\n"))
    expect_absent('.claude/rules')

    expect(read).to eq([['AGENTS.md', "# Root agents\n"], ['.claude/AGENTS.md', "# Nested agents\n"]])
  end

  it 'reads each Markdown file under .claude/rules/, subdirectories included, in path order, leaving others out' do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', "# Root\n"))
    expect_absent('.claude/CLAUDE.md')
    expect_contents('.claude/rules', listing(['.claude/rules/z.md', 'file'], ['.claude/rules/area', 'dir'],
                                             ['.claude/rules/notes.txt', 'file'], ['.claude/rules/a.md', 'symlink']))
    expect_contents('.claude/rules/a.md', contents_file('.claude/rules/a.md', "# A\n"))
    expect_contents('.claude/rules/area', listing(['.claude/rules/area/web.md', 'file'],
                                                  ['.claude/rules/area/deep', 'dir']))
    expect_contents('.claude/rules/area/deep', listing(['.claude/rules/area/deep/db.md', 'file']))
    expect_contents('.claude/rules/area/deep/db.md', contents_file('.claude/rules/area/deep/db.md', "# DB\n"))
    expect_contents('.claude/rules/area/web.md', contents_file('.claude/rules/area/web.md', "# Web\n"))
    expect_contents('.claude/rules/z.md', contents_file('.claude/rules/z.md', "# Z\n"))

    expect(read.map(&:first)).to eq(['CLAUDE.md', '.claude/rules/a.md', '.claude/rules/area/deep/db.md',
                                     '.claude/rules/area/web.md', '.claude/rules/z.md'])
  end

  it 'reads a rules file whatever the case of its .md' do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', "# Root\n"))
    expect_absent('.claude/CLAUDE.md')
    expect_contents('.claude/rules', listing(['.claude/rules/UPPER.MD', 'file']))
    expect_contents('.claude/rules/UPPER.MD', contents_file('.claude/rules/UPPER.MD', "# Upper\n"))

    expect(read.map(&:first)).to eq(['CLAUDE.md', '.claude/rules/UPPER.MD'])
  end

  it 'reads nothing when none of them is there' do
    expect_absent('CLAUDE.md', '.claude/CLAUDE.md', 'CLAUDE.local.md', 'AGENTS.md', '.claude/AGENTS.md',
                  '.claude/rules')

    expect(read).to eq([])
  end

  it 'fails as a tool on any answer but 404 Not Found' do
    fake_runner.expect_call(contents_call('CLAUDE.md'), exit_status: 1, stdout: '{"message":"Bad credentials"}',
                                                        stderr: "gh: Bad credentials (HTTP 401)\n")

    expect { read }.to raise_error(SkillSupport::GhError, /HTTP 401/)
  end

  it 'fails as a tool on a memory file that is a directory, or a .claude/rules that is a file' do
    expect_contents('CLAUDE.md', listing(['CLAUDE.md/x', 'file']))
    expect { read }.to raise_error(SkillSupport::UnexpectedResponse, /CLAUDE.md is a directory/)

    expect_absent('CLAUDE.md')
    expect_contents('.claude/CLAUDE.md', contents_file('.claude/CLAUDE.md', 'text'))
    expect_contents('.claude/rules', contents_file('.claude/rules', 'text'))
    expect { read }.to raise_error(SkillSupport::UnexpectedResponse, %r{\.claude/rules is a file})
  end

  it "fails as a tool on a symlink it can't read as a file, whatever its name, as one to a directory of rules is" do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', 'text'))
    expect_absent('.claude/CLAUDE.md')
    expect_contents('.claude/rules', listing(['.claude/rules/shared', 'symlink']))
    expect_contents('.claude/rules/shared', { 'name' => 'shared', 'path' => '.claude/rules/shared', 'type' => 'symlink',
                                              'target' => '../../shared-rules' })

    expect { read }.to raise_error(SkillSupport::UnexpectedResponse, /not a file/)
  end

  it 'fails as a tool on a submodule the listing gives as a file without a download_url, whatever its name' do
    expect_contents('CLAUDE.md', contents_file('CLAUDE.md', 'text'))
    expect_absent('.claude/CLAUDE.md')
    expect_contents('.claude/rules', [{ 'name' => 'vendor', 'path' => '.claude/rules/vendor', 'type' => 'file',
                                        'download_url' => nil }])

    expect { read }.to raise_error(SkillSupport::UnexpectedResponse, /vendor is a submodule/)
  end

  it 'fails as a tool on a submodule, or a listing entry outside its directory or unreadable' do
    [listing(['.claude/rules/vendor', 'submodule']), listing(['.claude/other.md', 'file']),
     [{ 'path' => ".claude/rules/a\nb.md", 'type' => 'file' }], ['.claude/rules/a.md']].each do |entries|
      expect_contents('CLAUDE.md', contents_file('CLAUDE.md', 'text'))
      expect_absent('.claude/CLAUDE.md')
      expect_contents('.claude/rules', entries)

      expect { read }.to raise_error(SkillSupport::UnexpectedResponse), entries.inspect
    end
  end
end
