# frozen_string_literal: true

require_relative '../lib/copilot_check/protected_paths'

RSpec.describe CopilotCheck::ProtectedPaths do
  subject(:policy) { described_class.new }

  it 'holds workflows and actions, any CLAUDE.md, and anything else under a .claude directory, ignoring case' do
    %w[.github/workflows/ci.yml .github/actions/setup/action.yml CLAUDE.md docs/claude.md .claude/rules/a.md
       vendor/tool/.claude/skills/x/SKILL.md .GitHub/Workflows/ci.yml .Claude/settings.json].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it 'holds any CLAUDE.local.md and any .mcp.json, at any depth, ignoring case' do
    %w[CLAUDE.local.md docs/CLAUDE.local.md skills/x/claude.LOCAL.md .mcp.json tools/server/.mcp.json
       .MCP.JSON].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds Copilot's rubric, where Copilot reads it, ignoring case" do
    %w[.github/copilot-instructions.md .GitHub/Copilot-Instructions.MD].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds anything under .github/instructions/, where Copilot's path-specific instructions are, ignoring case" do
    %w[.github/instructions/ruby.instructions.md .github/instructions/backend/api.instructions.md
       .github/instructions/README.md .GitHub/Instructions/Ruby.Instructions.MD].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds anything under .github/skills/, where Copilot's agent skills are, ignoring case" do
    %w[.github/skills/code-review/SKILL.md .github/skills/code-review/scripts/check.sh .github/skills/README.md
       .GitHub/Skills/Code-Review/SKILL.MD].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds anything under .agents/skills/, where a project can also keep Copilot's agent skills, ignoring case" do
    %w[.agents/skills/x/SKILL.md .agents/skills/x/scripts/check.sh .Agents/Skills/X/SKILL.MD].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it 'holds any AGENTS.md, GEMINI.md and REVIEW.md, the other files Copilot takes instructions from, at any ' \
     'depth, ignoring case' do
    %w[AGENTS.md GEMINI.md REVIEW.md docs/AGENTS.md skills/x/gemini.md lib/a/b/Review.MD agents.md].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "leaves a plan under a .claude directory's plans/ alone, at any depth, ignoring case, as Claude Code " \
     "doesn't load one" do
    %w[.claude/plans/a.md apps/x/.claude/plans/2026/a.md .Claude/Plans/a.md].each do |path|
      expect(policy.protected?(path)).to be(false), path
    end
  end

  it "holds a path the plans exemption doesn't fit: plans itself, a look-alike, another .claude directory in " \
     'the path, or an empty, . or .. segment' do
    %w[.claude/plans .claude/plans/.claude/settings.json .claude/rules/.claude/plans/x.md .claude/plans-old/x.md
       .claude/plans/../rules/x.md .claude/plans/./x.md .claude/plans//x.md].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds a plan that a name or directory protects regardless, as the plans exemption is only the .claude rule's" do
    %w[.claude/plans/CLAUDE.md .claude/plans/x/.mcp.json .github/skills/x/.claude/plans/y.md].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it 'holds a path that HFS+ or NTFS opens as a protected one, without default-ignorable code points or ' \
     'trailing dots and spaces' do
    [".claude\u200C/rules/x.md", 'CLAUDE.md.', 'CLAUDE.md ', '.claude./settings.json',
     ".github/workflows\u200B/ci.yml", "AGENTS.md\u00AD", '.github./copilot-instructions.md'].each do |path|
      expect(policy.protected?(path)).to be(true), path.inspect
    end
  end

  it 'holds a .claude or plans segment that only normalises to its name, rather than widen the exemption' do
    expect(policy.protected?('.claude/plans/x.md')).to be(false)
    [".claude/plans\u200C/.claude/x", '.claude/plans./x', ".claude/plans\u200C/x.md", ".claude\u200C/plans/x.md",
     '.claude/plans/ /x.md', '.claude/plans/.../x.md'].each do |path|
      expect(policy.protected?(path)).to be(true), path.inspect
    end
  end

  it 'holds a file named .claude, at any depth, as a symlink or submodule in place of the directory, ignoring case' do
    %w[.claude sub/.claude vendor/tool/.Claude].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it "holds a file at a protected directory's own path, as a symlink or submodule in its place, ignoring case" do
    %w[.github/workflows .github/actions .github/instructions .github/skills .agents/skills
       .GitHub/Workflows].each do |path|
      expect(policy.protected?(path)).to be(true), path
    end
  end

  it 'leaves other paths alone' do
    %w[.github/workflow.yml .github/CODEOWNERS docs/CLAUDE.md.bak skills/.claudex/a.md sub/.claudex
       github/workflows/ci.yml README.md CLAUDE.local.md.bak mcp.json .mcp.jsonc docs/mcp.json
       docs/.github/copilot-instructions.md .github/copilot-instructions.md.bak copilot-instructions.md
       .github/instruction/ruby.instructions.md docs/.github/instructions/ruby.instructions.md
       ruby.instructions.md AGENTS.md.bak docs/AGENTS REVIEWS.md GEMINI.mdx agents/README.md
       .github/skill/code-review/SKILL.md docs/.github/skills/code-review/SKILL.md
       skills/code-review/SKILL.md agents/skills/x docs/.agents/skills/x/SKILL.md .github/workflowsx
       docs/.github/workflows].each do |path|
      expect(policy.protected?(path)).to be(false), path
    end
  end

  it "holds every root path but a plan as a .claude directory's, where the user directory is a worktree of the " \
     'repository, and none of them elsewhere' do
    root = %w[skills/do/SKILL.md settings.json settings.local.json rules/x.md agents/x.md commands/x.md
              hooks/x.sh profiles/git-workflow.md README.md Skills/X]
    user_directory = described_class.new(user_directory: '')

    expect(root.reject { |path| user_directory.protected?(path) }).to eq([])
    expect(root.select { |path| policy.protected?(path) }).to eq([])
    expect(%w[plans/x.md Plans/2026/x.md].map { |path| user_directory.protected?(path) }).to eq([false, false])
    expect(%w[plans plans/../settings.json].map { |path| user_directory.protected?(path) }).to eq([true, true])
  end

  it "holds a path under the user directory as a .claude directory's where that is inside a worktree, as " \
     '~/.claude linked to ~/dotfiles/claude is, and nothing outside it' do
    claude = described_class.new(user_directory: 'claude')

    expect(%w[claude/skills/x/SKILL.md Claude/settings.json claude/rules/x.md claude].map do |path|
      claude.protected?(path)
    end).to all(be(true))
    expect(%w[claude/plans/x.md settings.json skills/x/SKILL.md claudex/x].map { |path| claude.protected?(path) })
      .to all(be(false))
    expect(described_class.new(user_directory: 'home/claude').protected?('home')).to be(true)
  end

  it 'compares paths composed, as HFS+ opens a decomposed name as the composed one' do
    imported = described_class.new.with_imports(["docs/caf\u00E9.md"])

    expect(imported.protected?("docs/cafe\u0301.md")).to be(true)
  end

  it 'holds an imported path and every directory above it, compared as a file system may open them, and no other' do
    imported = described_class.new.with_imports(%w[docs/notes/a.md .claude/plans/kept.md])

    expect(%w[docs/notes/a.md DOCS/Notes/A.md docs docs/notes .claude/plans/kept.md docs/notes/a.md.]
             .map { |path| imported.protected?(path) }).to all(be(true))
    expect(%w[docs/notes/b.md docs/notes/a.md/x .claude/plans/other.md notes/a.md]
             .map { |path| imported.protected?(path) }).to all(be(false))
  end
end
