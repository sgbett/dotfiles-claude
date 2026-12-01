# frozen_string_literal: true

RSpec.describe SkillSupport::InstructionFiles do
  it 'names the project memory, the AGENTS.md fallback and what switches it off, from the repository root' do
    expect([described_class::PROJECT_MEMORY, described_class::AGENTS_FALLBACK,
            described_class::AGENTS_FALLBACK_UNLESS])
      .to eq([%w[CLAUDE.md .claude/CLAUDE.md], %w[AGENTS.md .claude/AGENTS.md],
              %w[CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md]])
  end

  it 'names every instruction file name and the rules directory' do
    expect([described_class::FILE_NAMES, described_class::RULES_DIRECTORY])
      .to eq([%w[CLAUDE.md CLAUDE.local.md AGENTS.md], '.claude/rules'])
  end

  it 'takes only Markdown files under the rules directory as rules, whatever the case of the extension' do
    expect(%w[.claude/rules/a.md .claude/rules/area/b.md .claude/rules/notes.txt .claude/rules/a.MD .claude/rules/md]
             .map { |path| described_class.rule?(path) }).to eq([true, true, false, true, false])
  end
end
