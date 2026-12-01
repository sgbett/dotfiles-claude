# frozen_string_literal: true

require 'timeout'
require_relative 'support/gate_calls'

# `promote-check check` following the base's imports, in process: a pull
# request that would promote but for them, its base's tree and every file
# read after it.
RSpec.describe CopilotCheck::PromotionGate, 'following the base\'s imports' do
  include CopilotCheck::Testing::GateCalls

  let(:home) { sandbox.path('home') }

  # The pull request query and files steps for a pull request changing
  # +paths+ on +base+.
  def changing(*paths, base: CopilotCheck::Testing::GateCalls::BASE)
    { pull_request: { response: pull_request_response('changedFiles' => paths.length, 'baseRefOid' => base) },
      files: { pages: [paths.map { |path| { 'filename' => path } }] } }
  end

  # A gate run on a pull request changing +paths+, its base's +files+
  # (path to text) read as +reads+ lists them, by default each file in
  # the order given; +extra+ entries (links, submodules) join the tree,
  # which GitHub cuts off if +truncated+.
  def gate(paths, files, reads: files.values.map { |text| blob_read(text) }, extra: [], truncated: false)
    tree = base_tree(*files.map { |path, text| blob(path, text) }, *extra, truncated: truncated)
    expect_gate(**changing(*paths), imports: { tree: tree, reads: reads })
    run_promote_check(gate_arguments).last
  end

  def reasons(output)
    output['reasons'].map { |reason| reason['reason'] }
  end

  def held(output)
    [reasons(output), output['files']['github_text']['protected_paths']]
  end

  it 'holds a change to a file the base imports directly, and promotes one to a file nothing imports' do
    files = { 'CLAUDE.md' => "Read @docs/a.md first.\n", 'docs/a.md' => "A\n", 'docs/b.md' => "B\n" }

    expect(held(gate(%w[docs/a.md README.md], files.first(2).to_h)))
      .to eq([%w[protected_paths_changed], %w[docs/a.md]])
    expect(gate(%w[docs/b.md README.md], files.first(2).to_h).values_at('verdict', 'reasons')).to eq(['PROMOTE', []])
  end

  it "holds a change to a file imported through another import, resolved from the importing file's directory" do
    files = { 'CLAUDE.md' => "@docs/a.md\n", 'docs/a.md' => "See @b.md\n", 'docs/b.md' => "B\n" }

    expect(held(gate(%w[docs/b.md README.md], files))).to eq([%w[protected_paths_changed], %w[docs/b.md]])
  end

  it "holds a change to a file a subdirectory's CLAUDE.md, a .claude/CLAUDE.md or a rules file imports" do
    files = { '.claude/CLAUDE.md' => "@../one.md\n", '.claude/rules/style/ruby.md' => "@../../../two.md\n",
              'app/CLAUDE.md' => "@notes.md\n", 'app/notes.md' => "N\n", 'one.md' => "1\n", 'two.md' => "2\n" }
    reads = files.values_at('.claude/CLAUDE.md', '.claude/rules/style/ruby.md', 'app/CLAUDE.md', 'one.md', 'two.md',
                            'app/notes.md').map { |text| blob_read(text) }

    expect(held(gate(%w[app/notes.md one.md two.md], files, reads: reads)))
      .to eq([%w[protected_paths_changed], %w[app/notes.md one.md two.md]])
  end

  it 'holds #42 bar its rubric for its change to profiles/git-workflow.md, which the base imports from ~/.claude, ' \
     'where that is a worktree of the repository but the user directory is elsewhere' do
    claude = File.join(home, '.claude').tap { |path| FileUtils.mkdir_p(path) }
    paths = CopilotCheck::Testing::BaseTree::FILES_42 - %w[.github/copilot-instructions.md]
    base = CopilotCheck::Testing::BaseTree::BASE_42
    reads = [recorded_blob_read('blob-42-base-claude-md'), worktree_listing(sandbox.work_directory, claude),
             recorded_blob_read('blob-42-base-git-workflow'), recorded_blob_read('blob-42-base-work-organisation')]
    imports = { base: base, tree: base_tree(*CopilotCheck::Testing::BaseTree::TREE_42), reads: reads }
    claude_md = JSON.parse(fixture('rest/blob-42-base-claude-md.json'))['content'].unpack1('m')
    rules = { calls: memory_reads({ 'CLAUDE.md' => claude_md }, base: base) }
    expect_gate(**changing(*paths, base: base), imports: imports, rules_sources: rules)

    output = run_promote_check(gate_arguments(start: start_file(rules_sources: %w[CLAUDE.md])),
                               environment: gate_environment(CLAUDE_CONFIG_DIR: sandbox.path('config'))).last

    expect(held(output)).to eq([%w[protected_paths_changed], %w[profiles/git-workflow.md]])
    expect(output.to_json).not_to include(sandbox.root)
  end

  it 'holds when the base has gained or lost a rules source since setup, and not while it has the same ones' do
    expect_gate(rules_sources: { calls: memory_reads({ '.claude/CLAUDE.md' => "# Rules\n" }) })
    expect(reasons(run_promote_check(gate_arguments).last)).to eq(%w[rules_sources_changed])

    expect_gate(rules_sources: { calls: memory_reads({ '.claude/CLAUDE.md' => "# Rules\n" }) })
    output = run_promote_check(gate_arguments(start: start_file(rules_sources: %w[.claude/CLAUDE.md]))).last
    expect(output.values_at('verdict', 'reasons')).to eq(['PROMOTE', []])

    expect_gate(rules_sources: { calls: memory_reads({}).first(2) + [absent_read('CLAUDE.local.md'),
                                                                     absent_read('AGENTS.md'),
                                                                     absent_read('.claude/AGENTS.md'),
                                                                     memory_reads({}).last] })
    output = run_promote_check(gate_arguments(start: start_file(rules_sources: %w[CLAUDE.md]))).last
    expect([output['reasons'].first['reason'], output['reasons'].first['message']])
      .to eq(['rules_sources_changed', CopilotCheck::Reasons::HOLD_MESSAGES[:rules_sources_changed]])
  end

  it 'holds a plan the base imports from ~/.claude where the user directory is a worktree of the repository, ' \
     'mapping the import through it, and still promotes a plan it does not import' do
    claude = File.join(home, '.claude').tap { |path| FileUtils.mkdir_p(path) }
    common = sandbox.path('repository.git').tap { |path| FileUtils.mkdir_p(path) }
    files = { 'CLAUDE.md' => "@~/.claude/plans/kept.md\n", 'plans/kept.md' => "Kept\n" }
    identity = CopilotCheck::WorktreeIdentity
    work = sandbox.work_directory
    user_directory = [
      [['git', '-C', claude, *identity::TOP_LEVEL_AND_COMMON_DIRECTORY], { stdout: "#{claude}\n#{common}\n" }],
      [['git', '-C', work, *identity::TOP_LEVEL_AND_COMMON_DIRECTORY], { stdout: "#{work}\n#{common}\n" }]
    ]
    reads = [blob_read(files['CLAUDE.md']), worktree_listing(work, claude), blob_read(files['plans/kept.md'])]
    tree = base_tree(*files.map { |path, text| blob(path, text) })
    steps = { user_directory: { calls: user_directory }, imports: { tree: tree, reads: reads } }
    expect_gate(**changing('plans/kept.md', 'plans/other.md'), **steps)

    expect(held(run_promote_check(gate_arguments).last)).to eq([%w[protected_paths_changed], %w[plans/kept.md]])
  end

  it "holds a plan under .claude/plans/ that the base imports, and leaves one it doesn't" do
    files = { 'CLAUDE.md' => "@.claude/plans/kept.md\n", '.claude/plans/kept.md' => "Kept\n" }

    expect(held(gate(%w[.claude/plans/kept.md .claude/plans/other.md], files)))
      .to eq([%w[protected_paths_changed], %w[.claude/plans/kept.md]])
  end

  it 'holds a pull request adding a file the base imports but lacks, reading nothing for it' do
    files = { 'CLAUDE.md' => "@docs/new.md and @someone\n" }

    expect(held(gate(%w[docs/new.md README.md], files))).to eq([%w[protected_paths_changed], %w[docs/new.md]])
  end

  it 'protects a symlink an import or rules file goes through and its target in the repository, following it' do
    files = { 'CLAUDE.md' => "@shared/a.md\n", 'docs/a.md' => "@b.md\n", 'docs/b.md' => "B\n",
              '.claude/plans/p.md' => "P\n" }
    links = [link('shared', 'docs'), link('.claude/rules/plan.md', '../plans/p.md')]
    reads = [blob_read('../plans/p.md'), blob_read(files['.claude/plans/p.md']), blob_read(files['CLAUDE.md']),
             blob_read('docs'), blob_read(files['docs/a.md']), blob_read(files['docs/b.md'])]

    output = gate(%w[shared docs/b.md .claude/plans/p.md README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[shared docs/b.md .claude/plans/p.md]])
  end

  it 'takes the .md files under a linked rules directory as rules, protecting the link and each file' do
    files = { 'shared-rules/x.md' => "@../a.md\n", 'a.md' => "A\n" }
    reads = [blob_read('../shared-rules'), blob_read(files['shared-rules/x.md']), blob_read(files['a.md'])]

    output = gate(%w[shared-rules/x.md a.md .claude/rules README.md], files,
                  reads: reads, extra: [link('.claude/rules', '../shared-rules')])

    expect(held(output)).to eq([%w[protected_paths_changed], %w[shared-rules/x.md a.md .claude/rules]])
  end

  it 'takes the instruction files under a linked .claude directory as its own' do
    files = { 'config/claude/CLAUDE.md' => "@notes.md\n", 'config/claude/rules/r.md' => "R\n",
              'config/claude/notes.md' => "N\n" }
    reads = [blob_read('config/claude'), *files.values.map { |text| blob_read(text) }]

    output = gate(%w[config/claude/rules/r.md config/claude/notes.md], files,
                  reads: reads, extra: [link('.claude', 'config/claude')])

    expect(held(output)).to eq([%w[protected_paths_changed], %w[config/claude/rules/r.md config/claude/notes.md]])
  end

  it 'protects whatever a linked .claude directory leads to whole, its plans included' do
    files = { 'config/claude/settings.json' => "{}\n", 'config/claude/skills/x/SKILL.md' => "# X\n",
              'config/claude/plans/p.md' => "P\n" }
    paths = [*files.keys, 'README.md']

    output = gate(paths, files, reads: [blob_read('config/claude')], extra: [link('.claude', 'config/claude')])

    expect(held(output)).to eq([%w[protected_paths_changed], files.keys])
  end

  it 'protects the whole path a link under a .claude directory leads to where the base lacks it' do
    output = gate(%w[shared-skills/demo/SKILL.md README.md], {},
                  reads: [blob_read('../shared-skills')], extra: [link('.claude/skills', '../shared-skills')])

    expect(held(output)).to eq([%w[protected_paths_changed], %w[shared-skills/demo/SKILL.md]])
  end

  it 'protects the plans a linked .claude directory holds where another link loads them as skills' do
    files = { 'shared/plans/demo/SKILL.md' => "# Demo\n" }
    links = [link('.claude', 'shared'), link('app/.claude/skills', '../../shared')]

    output = gate(%w[shared/plans/demo/SKILL.md README.md], files,
                  reads: [blob_read('shared'), blob_read('../../shared')], extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[shared/plans/demo/SKILL.md]])
  end

  it 'takes a directory linked as a .claude directory as rules too where another link makes it one' do
    files = { 'shared/guide.md' => "@../target.md\n", 'target.md' => "T\n" }
    links = [link('.claude', 'shared'), link('app/.claude/rules', '../../shared')]
    reads = [blob_read('shared'), blob_read('../../shared'), *files.values.map { |text| blob_read(text) }]

    output = gate(%w[target.md README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[target.md]])
  end

  it 'resolves a path through a link one segment at a time, a link to the root included' do
    files = { 'CLAUDE.md' => "@shared/instructions.md\n", 'instructions.md' => "I\n" }
    reads = [blob_read(files['CLAUDE.md']), blob_read('.'), blob_read(files['instructions.md'])]

    output = gate(%w[instructions.md README.md], files, reads: reads, extra: [link('shared', '.')])

    expect(held(output)).to eq([%w[protected_paths_changed], %w[instructions.md]])
  end

  it 'reads two rules files whose names differ only in case, following the imports of each' do
    files = { '.claude/rules/A.md' => "@../../one.md\n", '.claude/rules/a.md' => "@../../two.md\n",
              'one.md' => "1\n", 'two.md' => "2\n" }

    expect(held(gate(%w[one.md two.md], files))).to eq([%w[protected_paths_changed], %w[one.md two.md]])
  end

  it 'holds a base with more links under .claude than it reads' do
    count = CopilotCheck::WalkBudget::MAX_LINK_READS + 1
    links = Array.new(count) { |index| link(format('.claude/skills/s%04d', index), "../../t#{index}") }
    reads = Array.new(count - 1) { |index| blob_read("../../t#{index}") }

    output = gate(%w[docs/x.md README.md], {}, reads: reads, extra: links)

    expect(output['files']['github_text']['unfollowed_imports']).to eq([{ 'case' => 'too_many_link_reads' }])
  end

  it 'protects whatever a link under a .claude directory leads to, as a linked skills directory' do
    files = { 'shared-skills/x/SKILL.md' => "# X\n" }

    output = gate(%w[shared-skills/x/SKILL.md README.md], files,
                  reads: [blob_read('../shared-skills')], extra: [link('.claude/skills', '../shared-skills')])

    expect(held(output)).to eq([%w[protected_paths_changed], %w[shared-skills/x/SKILL.md]])
  end

  it 'protects a directory a plans link and another link both lead to, in either order' do
    files = { 'shared/x/SKILL.md' => "# X\n" }
    [[link('.claude/plans', '../shared'), link('.claude/skills', '../shared'), '../shared'],
     [link('.claude/agents', '../shared'), link('.claude/plans', '../shared'), '../shared'],
     [link('.claude/plans/l', '../../shared'), link('.claude/skills', '../shared'), '../../shared', '../shared']]
      .each do |first, second, *targets|
        output = gate(%w[shared/x/SKILL.md README.md], files, reads: targets.map { |target| blob_read(target) },
                                                              extra: [first, second])

        expect(held(output)).to eq([%w[protected_paths_changed], %w[shared/x/SKILL.md]]), first['path']
      end
  end

  it 'holds a file whose runs give more candidates than it takes, as a line of @ does' do
    files = { 'CLAUDE.md' => "#{'@' * 4096}\n" }

    output = gate(%w[docs/x.md README.md], files)

    expect(output['files']['github_text']['unfollowed_imports'])
      .to eq([{ 'case' => 'too_many_candidates', 'path' => 'CLAUDE.md' }])
  end

  it "follows a link before a .. after it in a link's target, as a file system does, and protects both readings" do
    files = { 'dir/hidden.md' => "H\n", 'dir/sub/keep.md' => "K\n" }
    links = [link('alias', 'dir/sub'), link('.claude/rules/r.md', '../../alias/../hidden.md')]
    reads = [blob_read('../../alias/../hidden.md'), blob_read('dir/sub'), blob_read(files['dir/hidden.md'])]

    output = gate(%w[dir/hidden.md hidden.md dir/sub README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[dir/hidden.md hidden.md dir/sub]])
  end

  it 'follows an absolute link into a worktree segment by segment, a .. after it included' do
    target = "#{sandbox.work_directory}/dir/sub"
    files = { 'dir/hidden.md' => "H\n", 'dir/sub/keep.md' => "K\n" }
    links = [link('alias', target), link('.claude/rules/r.md', '../../alias/../hidden.md')]
    reads = [blob_read('../../alias/../hidden.md'), blob_read(target), worktree_listing(sandbox.work_directory),
             blob_read(files['dir/hidden.md'])]

    output = gate(%w[dir/hidden.md README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[dir/hidden.md]])
  end

  it "follows a link's target that climbs out of the repository and back in physically, a .. after a link included" do
    target = "../../../#{File.basename(sandbox.work_directory)}/alias/../hidden.md"
    files = { 'dir/hidden.md' => "H\n", 'dir/sub/keep.md' => "K\n" }
    links = [link('alias', 'dir/sub'), link('.claude/rules/r.md', target)]
    reads = [blob_read(target), worktree_listing(sandbox.work_directory), blob_read('dir/sub'),
             blob_read(files['dir/hidden.md'])]

    output = gate(%w[dir/hidden.md README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[dir/hidden.md]])
  end

  it 'goes through case variants of every directory on the way to a link target once, as d1/D1 to d20/D20' do
    lower = (1..20).map { |level| "d#{level}" }
    files = { "#{lower.join('/')}/x.md" => "L\n", "#{lower.join('/').upcase}/x.md" => "U\n" }
    links = [link('.claude/rules/r.md', "../../#{lower.join('/')}/x.md")]
    reads = [blob_read("../../#{lower.join('/')}/x.md"), *files.values.reverse.map { |text| blob_read(text) }]

    output = Timeout.timeout(10) { gate([*files.keys, 'README.md'], files, reads: reads, extra: links) }

    expect(held(output)).to eq([%w[protected_paths_changed], files.keys])
  end

  it 'follows every link a segment may name, as Alias and alias on a base that tells them apart' do
    files = { 'dir/hidden.md' => "D\n", 'dir/sub/k.md' => "K\n", 'first/hidden.md' => "F\n",
              'first/sub/k.md' => "K\n" }
    links = [link('Alias', 'first/sub'), link('alias', 'dir/sub'),
             link('.claude/rules/r.md', '../../alias/../hidden.md')]
    reads = [blob_read('../../alias/../hidden.md'), blob_read('first/sub'), blob_read('dir/sub'),
             blob_read(files['first/hidden.md']), blob_read(files['dir/hidden.md'])]

    output = gate(%w[first/hidden.md dir/hidden.md README.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[first/hidden.md dir/hidden.md]])
  end

  it 'ends links that lead back into their own directory at the visit cap, holding, reading each link once' do
    files = { '.claude/rules/x.md' => "X\n" }
    links = [link('.claude/rules/a', '.'), link('.claude/rules/b', '.')]

    output = gate(%w[docs/x.md README.md], files, reads: [blob_read('.')], extra: links)

    expect([reasons(output), output['files']['github_text']['unfollowed_imports']])
      .to eq([%w[import_graph_incomplete], [{ 'case' => 'too_many_visits' }]])
  end

  it 'takes the rules a directory holds from each link that leads to it, resolving their imports from each' do
    files = { 'shared/rule.md' => "@../../../target.md\n" }
    links = [link('.claude/rules/a', '../../shared'), link('app/.claude/rules/b', '../../../shared')]
    reads = [blob_read('../../shared'), blob_read('../../../shared'), blob_read(files['shared/rule.md']),
             worktree_listing(sandbox.work_directory)]

    output = gate(%w[target.md app/target.md], files, reads: reads, extra: links)

    expect(held(output)).to eq([%w[protected_paths_changed], %w[target.md app/target.md]])
  end

  it 'protects a rules link out of the repository, and the missing target of another, without holding for ' \
     'either, and holds a submodule among the rules' do
    links = [link('.claude/rules/abs', '/etc/rules'), link('.claude/rules/shared', '../../missing'),
             submodule('.claude/rules/vendor')]
    reads = [blob_read('/etc/rules'), worktree_listing(sandbox.work_directory), blob_read('../../missing')]

    output = gate(%w[missing/x.md README.md], {}, reads: reads, extra: links)

    expect([held(output), output['files']['github_text']['unfollowed_imports']])
      .to eq([[%w[protected_paths_changed import_graph_incomplete], %w[missing/x.md]],
              [{ 'case' => 'submodule', 'path' => '.claude/rules/vendor' }]])
  end

  it 'holds an import from the home directory when the environment names none' do
    files = { 'CLAUDE.md' => "@~/.claude/x.md\n" }
    expect_gate(**changing('docs/x.md', 'README.md'),
                imports: { tree: base_tree(blob('CLAUDE.md', files['CLAUDE.md'])),
                           reads: [blob_read(files['CLAUDE.md'])] })

    output = run_promote_check(gate_arguments, environment: {}).last

    expect(output['files']['github_text']['unfollowed_imports'])
      .to eq([{ 'case' => 'no_home_directory', 'path' => 'CLAUDE.md' }])
  end

  it 'reads each file of a cycle once, and promotes a change outside it' do
    files = { 'CLAUDE.md' => "@a.md\n", 'a.md' => "@b.md\n", 'b.md' => "@a.md @CLAUDE.md\n" }

    expect(gate(%w[docs/x.md README.md], files).values_at('verdict', 'reasons')).to eq(['PROMOTE', []])
  end

  it 'follows imports four hops from an instruction file, and holds an import five hops away as unfollowed' do
    chain = { 'CLAUDE.md' => "@h1.md\n", 'h1.md' => "@h2.md\n", 'h2.md' => "@h3.md\n", 'h3.md' => "@h4.md\n" }

    expect(held(gate(%w[h4.md README.md], chain.merge('h4.md' => "Four\n"))))
      .to eq([%w[protected_paths_changed], %w[h4.md]])

    output = gate(%w[h5.md README.md], chain.merge('h4.md' => "@h5.md\n"),
                  reads: chain.merge('h4.md' => "@h5.md\n").values.map { |text| blob_read(text) },
                  extra: [blob('h5.md', "Five\n")])
    expect([held(output), output['files']['github_text']['unfollowed_imports']])
      .to eq([[%w[protected_paths_changed import_graph_incomplete], %w[h5.md]],
              [{ 'case' => 'past_four_hops', 'path' => 'h4.md' }]])
  end

  it "protects but doesn't hold for an import five hops away of a file the base lacks, such as an email address" do
    chain = { 'CLAUDE.md' => "@h1.md\n", 'h1.md' => "@h2.md\n", 'h2.md' => "@h3.md\n", 'h3.md' => "@h4.md\n",
              'h4.md' => "Mail simon@example.com.\n" }

    expect(gate(%w[docs/x.md README.md], chain).values_at('verdict', 'reasons')).to eq(['PROMOTE', []])
  end

  it 'counts imports in fenced code blocks and code spans, which Markdown may not read as Claude Code does' do
    files = { 'CLAUDE.md' => "```\n@fenced.md\n```\nRun `cat @spanned.md -n`, or mail simon@example.com.\n" }

    expect(held(gate(%w[fenced.md spanned.md], files))).to eq([%w[protected_paths_changed], %w[fenced.md spanned.md]])
  end

  it 'holds a change to a file imported where Markdown, HTML or a URL may end the import' do
    {
      "See @docs/a.md#setup\n" => 'docs/a.md', "@docs/a.md<br>\n" => 'docs/a.md',
      "@docs/a.md<!-- x -->\n" => 'docs/a.md', "see <span>@docs/a.md</span>\n" => 'docs/a.md',
      "@docs/a.md*x*\n" => 'docs/a.md', "@docs/a.md[x](y)\n" => 'docs/a.md', "@docs/a.md~~x~~\n" => 'docs/a.md',
      "@docs/a.mdhttps://x.y\n" => 'docs/a.md', "- `curl -d @fixtures/payload.json`\n" => 'fixtures/payload.json',
      "x \\\#@a.md\n" => 'a.md', "[@docs/a.md](x)\n" => 'docs/a.md', "user@host.com@docs/a.md\n" => 'docs/a.md'
    }.each do |text, path|
      files = { 'CLAUDE.md' => text, path => "Imported\n" }

      expect(held(gate([path, 'README.md'], files))).to eq([%w[protected_paths_changed], [path]]), text.inspect
    end
  end

  it 'resolves .. in an import as written, and compares its path ignoring case' do
    files = { 'docs/CLAUDE.md' => "@../Notes/./Plan.md\n", 'notes/plan.md' => "Plan\n" }

    expect(held(gate(%w[NOTES/PLAN.md README.md], files))).to eq([%w[protected_paths_changed], %w[NOTES/PLAN.md]])
  end

  it 'holds a base it reads as a truncated tree, reading nothing more' do
    output = gate(%w[docs/x.md README.md], { 'CLAUDE.md' => "@a.md\n" }, reads: [], truncated: true)

    expect([reasons(output), output['files']['github_text']['unfollowed_imports']])
      .to eq([%w[import_graph_incomplete], [{ 'case' => 'tree_truncated' }]])
  end

  it "holds an import through a submodule, and a file that isn't UTF-8" do
    files = { 'CLAUDE.md' => "@vendor/tool/x.md @latin.md\n" }
    latin = blob('latin.md', 'x').merge('sha' => 'f' * 40)
    latin_read = [blob_call('f' * 40), JSON.generate('encoding' => 'base64', 'content' => ["\xFF@a.md".b].pack('m'))]

    output = gate(%w[docs/x.md README.md], files, reads: [blob_read(files['CLAUDE.md']), latin_read],
                                                  extra: [submodule('vendor/tool'), latin])

    expect(output['files']['github_text']['unfollowed_imports'])
      .to eq([{ 'case' => 'submodule', 'path' => 'vendor/tool' }, { 'case' => 'not_utf_8', 'path' => 'latin.md' }])
  end

  it 'holds a base whose imports need more file reads than it makes, stopping there' do
    imported = Array.new(CopilotCheck::WalkBudget::MAX_FILE_READS) { |index| "f#{index}.md" }
    files = { 'CLAUDE.md' => "#{imported.map { |path| "@#{path}" }.join(' ')}\n" }
    imported.each { |path| files[path] = "#{path}\n" }

    reads = files.values.first(CopilotCheck::WalkBudget::MAX_FILE_READS).map { |text| blob_read(text) }

    output = gate(%w[docs/x.md README.md], files, reads: reads)

    expect(output['files']['github_text']['unfollowed_imports']).to eq([{ 'case' => 'too_many_reads' }])
  end

  it 'walks the imports of a pull request held for another reason too, giving every reason' do
    files = { 'CLAUDE.md' => "@docs/a.md\n", 'docs/a.md' => "A\n" }
    expect_gate(**changing('CLAUDE.md', 'docs/a.md'),
                imports: { tree: base_tree(*files.map { |path, text| blob(path, text) }),
                           reads: files.values.map { |text| blob_read(text) } })

    output = run_promote_check(gate_arguments(outcome: 'timeout')).last

    expect(held(output)).to eq([%w[not_converged protected_paths_changed], %w[CLAUDE.md docs/a.md]])
  end
end
