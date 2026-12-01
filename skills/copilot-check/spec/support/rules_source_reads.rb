# frozen_string_literal: true

require_relative 'contents_calls'

module CopilotCheck
  module Testing
    # The rules sources' reads on a base commit through the contents API,
    # as `promote-check check` reads them to compare with the start file's.
    # GateCalls includes it, and BaseTree::Default answers them for a base
    # that has none.
    module RulesSourceReads
      NONE = ContentsCalls::NO_RULES_SOURCES

      # The read of +path+ on the +base+ commit through the contents API.
      def base_contents_call(path, base = GateCalls::BASE)
        ['gh', 'api', '--hostname', 'github.com', '-X', 'GET', "repos/#{GateCalls::HERE}/contents/#{path}", '-f',
         "ref=#{base}"]
      end

      # The rules sources' reads on +base+ where it holds +memory+, each
      # path with its text, and no .claude/rules: one of CLAUDE.md and
      # .claude/CLAUDE.md, so that the AGENTS.md fallback isn't read.
      def memory_reads(memory, base: GateCalls::BASE)
        calls = SkillSupport::InstructionFiles::PROJECT_MEMORY.map do |path|
          memory[path] ? file_read(path, memory[path], base: base) : absent_read(path, base: base)
        end
        [*calls, absent_read(SkillSupport::InstructionFiles::RULES_DIRECTORY, base: base)]
      end

      # The read of +path+ on +base+, answered with GitHub's 404.
      def absent_read(path, base: GateCalls::BASE)
        [base_contents_call(path, base), absent]
      end

      def absent
        { exit_status: 1, stdout: fixture('contents/rubric-not-found.json'),
          stderr: fixture('contents/rubric-not-found.stderr') }
      end

      # Each rules source's read on the default base, by its arguments,
      # with the 404 that says it isn't there.
      def no_rules_sources_answers
        NONE.to_h { |path| [base_contents_call(path), SkillSupport::CommandRunner::Result.new(**absent)] }
      end

      # The read of +path+ on +base+, answered with a file holding +text+.
      def file_read(path, text, base: GateCalls::BASE)
        [base_contents_call(path, base),
         { stdout: JSON.generate('type' => 'file', 'encoding' => 'base64', 'content' => [text].pack('m'),
                                 'path' => path) }]
      end

      # GateCalls' step after the imports: the rules sources' reads on the
      # base, each its arguments and result, for an example that expects
      # its own; by default, none is there (Default).
      def expect_rules_sources_step(calls: nil)
        return unless calls

        gate_runner.default_rules = false
        calls.each { |argv, result| fake_runner.expect_call(argv, **result) }
      end
    end
  end
end
