# frozen_string_literal: true

require 'digest'
require_relative 'rules_source_reads'

module CopilotCheck
  module Testing
    # A base commit's recursive tree and the blob reads that follow it, as
    # promote-check reads them to follow the base's imports, synthesised
    # from each file's text, or recorded (#42's base). GateCalls includes it.
    module BaseTree
      FILE_MODE = '100644'
      SYMLINK_MODE = '120000'
      DIRECTORY_MODE = '040000'
      SUBMODULE_MODE = '160000'
      # #42's base commit, and the recorded entries of its tree that the
      # specs need; its whole tree, and #42's files, hold text the fixture
      # policy rejects as a repository and a token, so these are taken from
      # the recording rather than committed whole.
      BASE_42 = 'bf1b5b64cd8e2a65ff2cfa2255fd1f5a47b9aa97'
      TREE_42 = [
        ['CLAUDE.md', FILE_MODE, 'blob', '93e43ea2ad442e7200c3c35d6e5fe13deaa9cca3'],
        ['README.md', FILE_MODE, 'blob', 'c4a4824e85cc62ae7a35d8c5134fb0a87aadeb33'],
        ['profiles', DIRECTORY_MODE, 'tree', '55770421d8a10a4e2e75a97c90c9d9b63f75e1b8'],
        ['profiles/git-workflow', DIRECTORY_MODE, 'tree', 'fd671a6ee0ac280196218391cb5434d42ecd5d5b'],
        ['profiles/git-workflow.md', FILE_MODE, 'blob', '1f2f874e272669c1ab96d7e36759216e06248def'],
        ['profiles/work-organisation.md', FILE_MODE, 'blob', '3e6bc7a25edf0120b4f419ae72d6a1dc6afd19b5'],
        ['settings.json', FILE_MODE, 'blob', 'de69ec0f9195ee9971587192974771ccb67a5e73'],
        ['skills', DIRECTORY_MODE, 'tree', '775e2acbef81f0c26fae8d072b554543889c12ab']
      ].map { |path, mode, type, sha| { 'path' => path, 'mode' => mode, 'type' => type, 'sha' => sha } }.freeze
      # The files #42 changes, as GitHub lists them.
      FILES_42 = %w[
        .github/copilot-instructions.md README.md docs/git-strategy-review.md profiles/git-workflow.md
        profiles/git-workflow/hooks.json profiles/git-workflow/hooks/.rubocop.yml
        profiles/git-workflow/hooks/push-guard
        profiles/git-workflow/hooks/push-guard.rb profiles/git-workflow/ruleset-project-release.json
        profiles/git-workflow/ruleset-tags.json profiles/git-workflow/setup.md settings.json
        skills/_support/spec/push_guard_spec.rb skills/repo-consistency/SKILL.md
        skills/repo-consistency/lib/repo_consistency/drift.rb
        skills/repo-consistency/lib/repo_consistency/hooks_entry.rb
        skills/repo-consistency/lib/repo_consistency/projection.rb
        skills/repo-consistency/lib/repo_consistency/repository_projection.rb
        skills/repo-consistency/lib/repo_consistency/repository_reader.rb
        skills/repo-consistency/lib/repo_consistency/ruleset_shape.rb
        skills/repo-consistency/lib/repo_consistency/skill_scan_reader.rb
        skills/repo-consistency/lib/repo_consistency/template.rb skills/repo-consistency/lib/repo_consistency/tier.rb
        skills/repo-consistency/lib/repo_consistency/tier_line.rb
        skills/repo-consistency/lib/repo_consistency/usage_error.rb
        skills/repo-consistency/lib/repo_consistency/vendored_paths.rb skills/repo-consistency/spec/audit_spec.rb
        skills/repo-consistency/spec/drift_spec.rb skills/repo-consistency/spec/fixtures/README.md
        skills/repo-consistency/spec/fixtures/rulesets/ruleset-scratch-28033488.json
        skills/repo-consistency/spec/fixtures/rulesets/ruleset-scratch-28033490.json
        skills/repo-consistency/spec/fixtures/rulesets/ruleset-scratch-28033491.json
        skills/repo-consistency/spec/support/recorded_run.rb skills/repo-consistency/spec/support/repository_answers.rb
        skills/repo-consistency/spec/support/script_calls.rb skills/repo-consistency/spec/support/template_fixture.rb
        skills/repo-consistency/spec/support/tree_answers.rb skills/repo-consistency/spec/tier_line_spec.rb
        skills/repo-security-purge/SKILL.md
      ].freeze

      # The runner a gate run is given: the fake runner, but for the reads
      # of the default base that every run reaching a verdict makes, so that
      # no example about something else need expect them. While
      # +default_base+, the read of its tree gets one without an
      # instruction file; while +default_rules+, each read of a rules
      # source gets GitHub's 404. Once an example expects its own reads,
      # they go to the fake runner like any other.
      class Default
        attr_writer :default_base, :default_rules

        # +answers+ are the default reads' results by their arguments.
        def initialize(runner, tree_call, answers)
          @runner = runner
          @tree_call = tree_call
          @answers = answers
          @default_base = true
          @default_rules = true
        end

        def run(argv, stdin: nil)
          answer = @answers[argv] if stdin.nil? && (argv == @tree_call ? @default_base : @default_rules)
          answer || @runner.run(argv, stdin: stdin)
        end
      end

      def gate_runner
        @gate_runner ||= Default.new(fake_runner, tree_call, default_answers)
      end

      def default_answers
        tree = JSON.generate(base_tree(blob('README.md', "# x\n")))
        { tree_call => SkillSupport::CommandRunner::Result.new(stdout: tree, stderr: '', exit_status: 0),
          **no_rules_sources_answers }
      end

      # GateCalls' last step: the tree of the +base+ commit, +tree+, and the
      # +reads+ that follow it in order (blob_read, recorded_blob_read and
      # worktree_listing give them). By default an example expects none,
      # and the run finds no instruction file in the base
      # (BaseTree::Default).
      def expect_imports_step(tree: nil, reads: [], base: GateCalls::BASE)
        return unless tree

        gate_runner.default_base = false
        fake_runner.expect_call(tree_call(base), stdout: as_json(tree))
        reads.each { |argv, stdout| fake_runner.expect_call(argv, stdout: stdout) }
      end

      def tree_call(base = GateCalls::BASE)
        ['gh', 'api', '--hostname', 'github.com', '-X', 'GET', "repos/#{GateCalls::HERE}/git/trees/#{base}", '-f',
         'recursive=1']
      end

      def blob_call(sha)
        ['gh', 'api', '--hostname', 'github.com', '-X', 'GET', "repos/#{GateCalls::HERE}/git/blobs/#{sha}"]
      end

      # A recursive tree's answer, its directories added for its +entries+.
      def base_tree(*entries, truncated: false)
        paths = entries.map { |entry| entry['path'] }
        directories = paths.flat_map { |path| parents(path) }.uniq - paths
        { 'sha' => 'e' * 40, 'tree' => (directories.map { |path| directory(path) } + entries).sort_by { _1['path'] },
          'truncated' => truncated }
      end

      # The git object id of a blob holding +text+, as git computes it.
      def blob_sha(text)
        Digest::SHA1.hexdigest("blob #{text.bytesize}\0#{text}")
      end

      def blob(path, text)
        { 'path' => path, 'mode' => FILE_MODE, 'type' => 'blob', 'sha' => blob_sha(text) }
      end

      def link(path, target)
        { 'path' => path, 'mode' => SYMLINK_MODE, 'type' => 'blob', 'sha' => blob_sha(target) }
      end

      def directory(path)
        { 'path' => path, 'mode' => DIRECTORY_MODE, 'type' => 'tree', 'sha' => 'd' * 40 }
      end

      def submodule(path)
        { 'path' => path, 'mode' => SUBMODULE_MODE, 'type' => 'commit', 'sha' => 'c' * 40 }
      end

      # The read of a blob holding +text+ (a file's text, or a link's
      # target), and GitHub's answer.
      def blob_read(text)
        sha = blob_sha(text)
        [blob_call(sha), JSON.generate('sha' => sha, 'size' => text.bytesize, 'encoding' => 'base64',
                                       'content' => [text].pack('m'))]
      end

      # A recorded blob's read: +name+ under rest/.
      def recorded_blob_read(name)
        recorded = fixture("rest/#{name}.json")
        [blob_call(JSON.parse(recorded)['sha']), recorded]
      end

      # git's listing of the worktrees at +paths+, read in +checkout+.
      def worktree_listing(*paths, checkout: sandbox.work_directory)
        [['git', '-C', checkout, 'worktree', 'list', '--porcelain', '-z'],
         paths.map { |path| "worktree #{path}\0HEAD #{GateCalls::HEAD}\0branch refs/heads/master\0\0" }.join]
      end

      private

      # "a/b/c.md" is in "a" and "a/b".
      def parents(path)
        segments = path.split('/')[0...-1]
        segments.each_index.map { |index| segments.first(index + 1).join('/') }
      end
    end
  end
end
