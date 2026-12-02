# frozen_string_literal: true

require_relative 'check'
require_relative 'markers'

module RepoConsistency
  module InStep
    # What the hook prints on stderr, each problem leading with its fix. It
    # names labels, paths and line numbers, never a file's text, and replaces
    # any control or formatting character in a path, which could otherwise
    # rewrite the terminal or reorder what it shows.
    module Report
      NAME = 'in-step'
      OUT_OF_STEP = 'bring the others into step and stage them in this commit'
      MARKER_FIXES = {
        unclosed: 'close the block, or remove its opening marker',
        nested: 'close the open block before opening another, as blocks do not nest',
        mismatched: 'make the closing marker name the block it closes',
        malformed: 'write the marker as a label of a-z, 0-9 and -, on a line of its own'
      }.freeze
      UNPRINTABLE = /[\p{Cc}\p{Cf}]/

      module_function

      def render(problems)
        problems.map { |problem| describe(problem) }.join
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

      def out_of_step(problem)
        lines = problem.unchanged.map { |block| "  not changed: #{place(block)}\n" } +
                problem.changed.map { |block| "  changed:     #{place(block)}\n" }
        "#{NAME}: #{OUT_OF_STEP}; blocks marked \"#{problem.label}\":\n#{lines.join}"
      end

      def lone(block)
        "#{NAME}: mark the block this one restates, or remove its markers; " \
          "\"#{block.label}\" marks one block only:\n  #{place(block)}\n"
      end

      def marker_fault(fault)
        detail = fault.open_label ? ", inside \"#{fault.open_label}\"" : ''
        label = fault.label ? " \"#{fault.label}\"" : ''
        "#{NAME}: #{MARKER_FIXES.fetch(fault.kind)}; #{fault.kind} marker#{label}#{detail}:\n  " \
          "#{clean(fault.path)} line #{fault.line}\n"
      end

      def place(block)
        "#{clean(block.path)} lines #{block.first_line}-#{block.last_line}"
      end

      def clean(text)
        text.to_s.scrub('?').gsub(UNPRINTABLE, '?')
      end

      private_class_method :describe, :out_of_step, :lone, :marker_fault, :place, :clean
    end
  end
end
