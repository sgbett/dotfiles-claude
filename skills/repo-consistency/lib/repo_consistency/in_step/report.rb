# frozen_string_literal: true

require_relative 'check'
require_relative 'markers'

module RepoConsistency
  module InStep
    # What the hook prints on stderr, each problem leading with its fix. It
    # names labels, paths and line numbers, never a file's text. A path is
    # quoted, so it reads as data, and any control, formatting or separator
    # character in it replaced, as one could rewrite the terminal, reorder
    # what it shows or start a line that passes for the hook's own.
    module Report
      NAME = 'in-step'
      OUT_OF_STEP = 'bring the others into step and stage them in this commit'
      MARKER_FIXES = {
        unclosed: 'close the block, or remove its opening marker',
        nested: 'close the open block before opening another, as blocks do not nest',
        mismatched: 'make the closing marker name the block it closes',
        malformed: 'write the marker as a label of a-z, 0-9 and -, on a line of its own',
        unclosed_fence: 'close the code fence, as one left open hides every marker after it'
      }.freeze
      FAULT_NAMES = { unclosed_fence: 'code fence left open over a marker' }.freeze
      OWNER_ONLY = "#{NAME}: only the repository's owner may skip this check\n".freeze
      UNPRINTABLE = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/

      module_function

      def render(problems)
        problems.map { |problem| describe(problem) }.join + OWNER_ONLY
      end

      # A fault in the hook itself, which stops the commit as drift would but
      # is not drift.
      def fault(error)
        message = clean(error.message.to_s.gsub(/\s*\n\s*/, ' ').strip)
        "#{NAME}: fault in the hook itself, not drift; the commit stops until it is fixed: #{message}\n"
      end

      def describe(problem)
        case problem
        when Check::OutOfStep then out_of_step(problem)
        when Check::Lone then lone(problem.block)
        when Fault then marker_fault(problem)
        end
      end

      # A block that left the group, its content kept, is named by its lines
      # in HEAD, as the index no longer marks it.
      def out_of_step(problem)
        lines = problem.unchanged.map { |block| "  not changed: #{place(block)}\n" } +
                problem.changed.map { |block| "  changed:     #{place(block)}\n" } +
                problem.left.map { |block| "  left group:  #{place(block)} in HEAD\n" }
        "#{NAME}: #{OUT_OF_STEP}; blocks marked \"#{problem.label}\":\n#{lines.join}"
      end

      def lone(block)
        "#{NAME}: mark the block this one restates, or remove its markers; " \
          "\"#{block.label}\" marks one block only:\n  #{place(block)}\n"
      end

      def marker_fault(fault)
        detail = fault.open_label ? ", inside \"#{fault.open_label}\"" : ''
        label = fault.label ? " \"#{fault.label}\"" : ''
        name = FAULT_NAMES.fetch(fault.kind) { "#{fault.kind} marker" }
        "#{NAME}: #{MARKER_FIXES.fetch(fault.kind)}; #{name}#{label}#{detail}:\n  " \
          "#{quoted(fault.path)} line #{fault.line}\n"
      end

      def place(block)
        "#{quoted(block.path)} lines #{block.first_line}-#{block.last_line}"
      end

      # A quote or backslash in the path is escaped, so the quotes around it
      # are always its own.
      def quoted(path)
        "\"#{clean(path).gsub(/["\\]/) { |character| "\\#{character}" }}\""
      end

      def clean(text)
        text.to_s.scrub('?').gsub(UNPRINTABLE, '?')
      end

      private_class_method :describe, :out_of_step, :lone, :marker_fault, :place, :quoted, :clean
    end
  end
end
