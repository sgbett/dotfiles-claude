# frozen_string_literal: true

# The real hook, scripts/hooks/pre-commit, run by git in the sandbox's
# repository, whose own configuration alone names it. Marker lines are built
# from quoted strings, never a heredoc, so that this file holds no line the
# hook would read as a Ruby marker.
RSpec.describe 'scripts/hooks/pre-commit' do
  let(:pair_md) { ['intro', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', 'outro'] }
  let(:pair_rb) { ['A = 1', '# in-step: pair', '# one', '# two', '# /in-step: pair'] }
  let(:owner_only) { "in-step: only the repository's owner may skip this check\n" }

  def write(path, lines)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, lines.map { |line| "#{line}\n" }.join)
  end

  def git(*arguments)
    output, status = Open3.capture2e('git', *arguments)
    raise "git #{arguments.join(' ')} failed: #{output}" unless status.success?

    output
  end

  # The hook's stderr and whether git made the commit.
  def commit(*arguments)
    before = commits
    _stdout, stderr, status = Open3.capture3('git', 'commit', '--quiet', '-m', 'change', *arguments)
    expect(status.success?).to eq(commits > before), "exit #{status.exitstatus} but #{commits - before} commits"
    [status.success?, stderr]
  end

  def commits
    output, _stderr, status = Open3.capture3('git', 'rev-list', '--count', 'HEAD')
    status.success? ? output.to_i : 0
  end

  def replace(lines, from, to)
    lines.map { |line| line == from ? to : line }
  end

  before do
    git('config', 'core.hooksPath', File.join(repository_root, 'scripts', 'hooks'))
  end

  context 'with a pair committed' do
    before do
      write('a.md', pair_md)
      write('lib/b.rb', pair_rb)
      write('notes.md', ['no markers here'])
      git('add', '.')
      expect(commit).to eq([true, ''])
    end

    it 'fails a commit that changes one block, naming the others and how to bring them into step' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      git('add', 'a.md')

      expect(commit).to eq([false, 'in-step: bring the others into step and stage them in this commit; blocks marked ' \
                                   "\"pair\":\n  not changed: \"lib/b.rb\" lines 2-5\n  " \
                                   "changed:     \"a.md\" lines 2-5\n#{owner_only}"])
    end

    it 'passes a commit that changes every block, one that renames a file, and one that touches no block' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      write('lib/b.rb', replace(pair_rb, '# two', '# TWO'))
      git('add', '.')
      expect(commit).to eq([true, ''])

      git('mv', 'a.md', 'c.md')
      expect(commit).to eq([true, ''])

      write('c.md', [*replace(pair_md, 'two', 'TWO'), 'after the block'])
      write('notes.md', ['changed'])
      git('add', '.')
      expect(commit).to eq([true, ''])
    end

    it 'fails a deletion inside a block' do
      write('a.md', pair_md - ['two'])
      git('add', 'a.md')

      expect(commit.last).to include('not changed: "lib/b.rb" lines 2-5', 'changed:     "a.md" lines 2-4')
    end

    it 'fails a label that marks one block only' do
      write('c.md', ['<!-- in-step: alone -->', 'text', '<!-- /in-step: alone -->'])
      git('add', 'c.md')

      expect(commit.last).to eq('in-step: mark the block this one restates, or remove its markers; "alone" marks ' \
                                "one block only:\n  \"c.md\" lines 1-3\n#{owner_only}")
    end

    it 'fails an unclosed marker and a nested one' do
      write('c.md', ['<!-- in-step: open -->', 'text'])
      write('d.rb', ['# in-step: outer', '# in-step: inner', '# /in-step: inner', '# /in-step: outer'])
      git('add', 'c.md', 'd.rb')

      stderr = commit.last

      expect(stderr).to include("unclosed marker \"open\":\n  \"c.md\" line 1\n")
      expect(stderr).to include("nested marker \"inner\", inside \"outer\":\n  \"d.rb\" line 2\n")
    end

    it 'takes no marker from a fenced code block' do
      write('c.md', ['```markdown', '<!-- in-step: shown -->', '<!-- /in-step: shown -->', '```'])
      git('add', 'c.md')

      expect(commit).to eq([true, ''])
    end

    it 'fails a block whose markers share a typo, in a file holding no marker spelt right' do
      write('c.md', ['<!-- in-step : pair -->', 'one', 'two', '<!-- /in-step : pair -->'])
      git('add', 'c.md')

      expect(commit.last).to include("malformed marker:\n  \"c.md\" line 1\n")
    end

    it 'reads HEAD for a changed file whose name a pathspec would take for magic' do
      write(':x.md', pair_md)
      git('add', '.')
      expect(commit).to eq([true, ''])

      write(':x.md', replace(pair_md, 'two', 'TWO'))
      git('add', '.')
      expect(commit.last).to include('changed:     ":x.md" lines 2-5')
    end

    it 'fails a fence left open over a marker, which would otherwise hide it' do
      write('a.md', ['```', *replace(pair_md, 'two', 'TWO')])
      git('add', 'a.md')

      expect(commit.last).to include("code fence left open over a marker:\n  \"a.md\" line 1\n")
    end

    it 'passes a block added whole to the group, and one removed whole, the others untouched' do
      write('c.md', ['<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->'])
      git('add', 'c.md')
      expect(commit).to eq([true, ''])

      write('a.md', %w[intro outro])
      git('add', 'a.md')
      expect(commit).to eq([true, ''])
    end

    it 'fails a change inside a block when a block also joins the group' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      write('c.md', ['<!-- in-step: pair -->', 'one', 'TWO', '<!-- /in-step: pair -->'])
      git('add', 'a.md', 'c.md')

      expect(commit.last).to include('not changed: "lib/b.rb" lines 2-5')
    end

    it 'fails a block removed whole that leaves its label with one' do
      git('rm', '--quiet', 'lib/b.rb')

      expect(commit.last).to include("\"pair\" marks one block only:\n  \"a.md\" lines 2-5\n")
    end

    it 'judges only the paths `commit -- <path>` commits, whatever else is staged' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      write('lib/b.rb', replace(pair_rb, '# two', '# TWO'))
      git('add', 'a.md', 'lib/b.rb')

      expect(commit('--', 'a.md').last).to include('not changed: "lib/b.rb" lines 2-5')

      write('notes.md', ['changed'])
      expect(commit('--', 'notes.md')).to eq([true, ''])
    end

    it 'judges what `commit -a` commits from the working tree' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      expect(commit('-a').last).to include('not changed: "lib/b.rb" lines 2-5')

      write('lib/b.rb', replace(pair_rb, '# two', '# TWO'))
      expect(commit('-a')).to eq([true, ''])
    end

    it 'judges the index, not a change left unstaged in the working tree' do
      write('a.md', replace(pair_md, 'two', 'TWO'))
      write('lib/b.rb', replace(pair_rb, '# two', '# TWO'))
      git('add', 'a.md')

      expect(commit.last).to include('not changed: "lib/b.rb" lines 2-5')
    end

    it 'judges a marked file that becomes a symlink as its blocks leaving the group, not as a fault' do
      File.delete('a.md')
      File.symlink('notes.md', 'a.md')
      git('add', 'a.md')

      expect(commit.last).to include("\"pair\" marks one block only:\n  \"lib/b.rb\" lines 2-5\n")
    end

    context 'with a third block in the group' do
      before do
        write('c.md', ['<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->'])
        git('add', 'c.md')
        expect(commit).to eq([true, ''])
      end

      it 'passes a marked file that becomes a symlink, and a symlink that becomes a marked file' do
        File.delete('a.md')
        File.symlink('notes.md', 'a.md')
        git('add', 'a.md')
        expect(commit).to eq([true, ''])

        File.delete('a.md')
        write('a.md', pair_md)
        git('add', 'a.md')
        expect(commit).to eq([true, ''])
      end

      it 'names a block whose markers are removed, its text kept, as having left the group' do
        write('a.md', pair_md - ['<!-- in-step: pair -->', '<!-- /in-step: pair -->'])
        git('add', 'a.md')

        stderr = commit.last

        expect(stderr).to include("  left group:  \"a.md\" lines 2-5 in HEAD\n")
        expect(stderr).to include('not changed: "c.md" lines 1-4', 'not changed: "lib/b.rb" lines 2-5')
        expect(stderr).not_to include('changed:     ')
      end

      it 'names a block wrapped in a code fence, which hides it with none of its lines removed, as having left' do
        write('c.md', ['```', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', '```'])
        git('add', 'c.md')
        expect(commit.last).to include("  left group:  \"c.md\" lines 1-4 in HEAD\n",
                                       'not changed: "a.md" lines 2-5', 'not changed: "lib/b.rb" lines 2-5')

        write('a.md', replace(pair_md, 'two', 'TWO'))
        git('add', 'a.md')
        expect(commit.last).to include("  left group:  \"c.md\" lines 1-4 in HEAD\n",
                                       'changed:     "a.md" lines 2-5', 'not changed: "lib/b.rb" lines 2-5')
      end

      it 'passes the same block removed whole' do
        write('c.md', ['```', '```'])
        git('add', 'c.md')

        expect(commit).to eq([true, ''])
      end

      it 'names a block hidden by an opening fence added above it, which a later fence closes' do
        write('c.md', ['<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', '```', 'code', '```'])
        git('add', 'c.md')
        expect(commit).to eq([true, ''])

        write('c.md', ['```', '<!-- in-step: pair -->', 'one', 'two', '<!-- /in-step: pair -->', '```', 'code', '```'])
        git('add', 'c.md')
        expect(commit.last).to include("  left group:  \"c.md\" lines 1-4 in HEAD\n")
      end

      it 'names a block whose file is renamed to a kind the check does not read as having left' do
        git('mv', 'c.md', 'c.txt')

        expect(commit.last).to include("  left group:  \"c.md\" lines 1-4 in HEAD\n")
      end
    end

    it 'passes a block that joins the group directly above another of its label, though git runs the two together' do
      write('a.md', ['intro', '<!-- in-step: pair -->', 'new', '<!-- /in-step: pair -->', *pair_md.drop(1)])
      git('add', 'a.md')

      expect(commit).to eq([true, ''])
    end
  end

  context 'with two blocks of a label back to back' do
    let(:block) { ->(text) { ['<!-- in-step: x -->', text, '<!-- /in-step: x -->'] } }

    before do
      write('a.md', [*block.call('new'), *block.call('old')])
      write('b.md', block.call('old'))
      git('add', '.')
      expect(commit).to eq([true, ''])
    end

    it 'passes the first removed whole, though git keeps the opening marker the two share' do
      write('a.md', block.call('old'))
      git('add', 'a.md')

      expect(git('diff', '--cached', '-U0')).to include('@@ -2,3 +1,0 @@')
      expect(commit).to eq([true, ''])
    end

    it 'names the first as having left when its content stays, unmarked' do
      write('a.md', ['new', *block.call('old')])
      git('add', 'a.md')

      expect(commit.last).to include("  left group:  \"a.md\" lines 1-3 in HEAD\n")
    end
  end

  context 'with a block whose old copy the diff removes whole, its rewrite keeping a neighbouring line' do
    let(:shared) { ['<!-- in-step: x -->', 'shared text', '<!-- /in-step: x -->'] }

    before do
      write('a.md', [*shared, 'Para one', 'Para two', 'Para three'])
      write('b.md', shared)
      write('c.md', ['existing line'])
      git('add', '.')
      expect(commit).to eq([true, ''])
    end

    it 'fails the block moved down its file and rewritten, the other copy untouched' do
      write('a.md', ['Para one', 'Para two', shared.first, 'DIVERGED TEXT', 'Para three', shared.last])
      git('add', 'a.md')

      expect(commit.last).to include("  not changed: \"b.md\" lines 1-3\n")
    end

    it 'fails the block moved to another file and rewritten, the other copy untouched' do
      write('a.md', ['Para one', 'Para two', 'Para three'])
      write('c.md', ['<!-- in-step: x -->', 'DIVERGED', 'existing line', '<!-- /in-step: x -->'])
      git('add', 'a.md', 'c.md')

      expect(commit.last).to include("  not changed: \"b.md\" lines 1-3\n")
    end
  end

  it 'counts a deletion against the block it was in, not the next, when an earlier block of its label leaves' do
    block = ->(*lines) { ['<!-- in-step: x -->', *lines, '<!-- /in-step: x -->'] }
    write('a.md', [*block.call('z'), *block.call('a1', 'gone'), *block.call('a2', 'more')])
    write('b.md', block.call('b', 'gone'))
    git('add', '.')
    expect(commit).to eq([true, ''])

    write('a.md', ['z', *block.call('a1'), *block.call('a2', 'more')])
    write('b.md', block.call('b'))
    git('add', '.')

    expect(commit.last).to include("  not changed: \"a.md\" lines 5-8\n",
                                   "  left group:  \"a.md\" lines 1-3 in HEAD\n")
  end

  it 'counts a block whose text is new as changed where a fault stopped HEAD being read, as an edit past it might be' do
    write('a.md', ['<!-- in-step: bad -->', 'text', '<!-- in-step: x -->', 'same', '<!-- /in-step: x -->'])
    write('b.md', ['<!-- in-step: x -->', 'same', '<!-- /in-step: x -->'])
    git('add', '.')
    expect(commit('--no-verify')).to eq([true, ''])

    write('a.md', ['text', '<!-- in-step: x -->', 'changed', '<!-- /in-step: x -->'])
    git('add', 'a.md')

    expect(commit.last).to include('not changed: "b.md" lines 1-3', 'changed:     "a.md" lines 2-4')
  end

  it 'counts a block rewritten with respaced markers as changed where a fault stopped HEAD being read' do
    write('a.md', ['<!-- in-step: bad -->', 'text', '<!-- in-step: x -->', 'same', '<!-- /in-step: x -->'])
    write('b.md', ['<!-- in-step: x -->', 'same', '<!-- /in-step: x -->'])
    git('add', '.')
    expect(commit('--no-verify')).to eq([true, ''])

    write('a.md', ['text', '<!--  in-step: x -->', 'changed', '<!--  /in-step: x -->'])
    git('add', 'a.md')

    expect(commit.last).to include('not changed: "b.md" lines 1-3')
  end

  it 'ignores GIT_DIFF_OPTS, whose context would count a block three lines from the changed one as changed' do
    block = ->(text) { ['<!-- in-step: near -->', text, '<!-- /in-step: near -->'] }
    write('a.md', [*block.call('one'), 'gap', *block.call('two')])
    git('add', 'a.md')
    expect(commit).to eq([true, ''])

    ENV['GIT_DIFF_OPTS'] = '--unified=3'
    write('a.md', [*block.call('ONE'), 'gap', *block.call('two')])
    git('add', 'a.md')

    expect(commit.last).to include("not changed: \"a.md\" lines 5-7\n  changed:     \"a.md\" lines 1-3\n")
  end

  it 'reports a launcher that is there but not executable as missing or not executable' do
    top = sandbox.path('copy')
    FileUtils.mkdir_p([File.join(top, 'scripts', 'hooks'), File.join(top, 'skills', '_support', 'bin')])
    FileUtils.cp(File.join(repository_root, 'scripts', 'hooks', 'pre-commit'), File.join(top, 'scripts', 'hooks'))
    File.write(File.join(top, 'skills', '_support', 'bin', 'ruby-launch'), "#!/bin/sh\nexit 0\n")

    _stdout, stderr, status = Open3.capture3(File.join(top, 'scripts', 'hooks', 'pre-commit'))

    expect(status.exitstatus).to eq(1)
    expect(stderr).to end_with("/skills/_support/bin/ruby-launch is missing or not executable\n")
  end

  it 'passes commits without markers, the first one included' do
    write('README.md', ['# A project'])
    write('lib/a.rb', ['A = 1'])
    git('add', '.')
    expect(commit).to eq([true, ''])

    write('README.md', ['# A project', 'more'])
    git('add', '.')
    expect(commit).to eq([true, ''])
  end

  it 'is committed executable' do
    expect(git('-C', repository_root, 'ls-files', '--stage', '--', 'scripts/hooks/pre-commit')).to start_with('100755 ')
  end
end
