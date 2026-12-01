# frozen_string_literal: true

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
    expect_gate(**changing(*paths, base: base), imports: imports)

    output = run_promote_check(gate_arguments,
                               environment: gate_environment(CLAUDE_CONFIG_DIR: sandbox.path('config'))).last

    expect(held(output)).to eq([%w[protected_paths_changed], %w[profiles/git-workflow.md]])
    expect(output.to_json).not_to include(sandbox.root)
  end

  it 'holds a plan the base imports from ~/.claude where the user directory is a worktree of the repository, ' \
     'mapping the import through it, and still promotes a plan it does not import' do
    claude = File.join(home, '.claude').tap { |path| FileUtils.mkdir_p(path) }
    common = sandbox.path('repository.git').tap { |path| FileUtils.mkdir_p(path) }
    files = { 'CLAUDE.md' => "@~/.claude/plans/kept.md\n", 'plans/kept.md' => "Kept\n" }
    identity = CopilotCheck::WorktreeIdentity
    user_directory = [
      [['git', '-C', claude, *identity::TOP_LEVEL_AND_COMMON_DIRECTORY], { stdout: "#{claude}\n#{common}\n" }],
      [['git', '-C', sandbox.work_directory, *identity::COMMON_DIRECTORY], { stdout: "#{common}\n" }]
    ]
    reads = [blob_read(files['CLAUDE.md']), worktree_listing(sandbox.work_directory), blob_read(files['plans/kept.md'])]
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

  it 'reads each file of a cycle once, and promotes a change outside it' do
    files = { 'CLAUDE.md' => "@a.md\n", 'a.md' => "@b.md\n", 'b.md' => "@a.md @CLAUDE.md\n" }

    expect(gate(%w[docs/x.md README.md], files).values_at('verdict', 'reasons')).to eq(['PROMOTE', []])
  end

  it 'follows imports four hops from an instruction file, and holds an import five hops away as unfollowed' do
    chain = { 'CLAUDE.md' => "@h1.md\n", 'h1.md' => "@h2.md\n", 'h2.md' => "@h3.md\n", 'h3.md' => "@h4.md\n" }

    expect(held(gate(%w[h4.md README.md], chain.merge('h4.md' => "Four\n"))))
      .to eq([%w[protected_paths_changed], %w[h4.md]])

    output = gate(%w[docs/x.md README.md], chain.merge('h4.md' => "@h5.md\n"))
    expect([reasons(output), output['files']['github_text']['unfollowed_imports']])
      .to eq([%w[import_graph_incomplete], [{ 'case' => 'past_four_hops', 'path' => 'h4.md' }]])
  end

  it 'skips imports in fenced code blocks and code spans, and takes an email address for none' do
    files = { 'CLAUDE.md' => "```\n@fenced.md\n```\nRun `cat @spanned.md -n`, or mail simon@example.com.\n" }

    expect(gate(%w[fenced.md spanned.md], files).values_at('verdict', 'reasons')).to eq(['PROMOTE', []])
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
    imported = Array.new(CopilotCheck::ImportWalk::MAX_FILE_READS) { |index| "f#{index}.md" }
    files = { 'CLAUDE.md' => "#{imported.map { |path| "@#{path}" }.join(' ')}\n" }
    imported.each { |path| files[path] = "#{path}\n" }

    reads = files.values.first(CopilotCheck::ImportWalk::MAX_FILE_READS).map { |text| blob_read(text) }

    output = gate(%w[docs/x.md README.md], files, reads: reads)

    expect(output['files']['github_text']['unfollowed_imports']).to eq([{ 'case' => 'too_many_reads' }])
  end

  it 'walks no import of a pull request held already' do
    expect_gate(**changing('CLAUDE.md', 'README.md'), imports: { walked: false })

    expect(reasons(run_promote_check(gate_arguments).last)).to eq(%w[protected_paths_changed])
  end
end
