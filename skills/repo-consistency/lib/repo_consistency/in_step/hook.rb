# frozen_string_literal: true

require_relative 'check'
require_relative 'markers'
require_relative 'report'
require_relative 'staged_changes'

module RepoConsistency
  module InStep
    # The pre-commit hook: judges the commit git is about to make and prints
    # any problem on stderr. Outside the skills' JSON contract, it keeps the
    # contract's exit codes: 0 to go on, 2 for a commit out of step, and 1
    # for a fault in the hook itself, which fails closed.
    class Hook
      PROCEED = 0
      FAULT = 1
      OUT_OF_STEP = 2

      def self.call(runner:, err:)
        new(StagedChanges.new(runner), err).call
      end

      def initialize(staged, err)
        @staged = staged
        @err = err
      end

      def call
        problems = judge
        return PROCEED if problems.empty?

        @err.write(Report.render(problems))
        OUT_OF_STEP
      rescue StandardError => e
        @err.write(Report.fault(e))
        FAULT
      end

      private

      def judge
        edits, base_holders = marker_changes
        return [] if edits.empty?

        index = parse_each(@staged.index_holders) { |path| @staged.index_text(path) }
        base = parse_each(edits.filter_map(&:old_path) & base_holders) { |path| @staged.base_text(path) }
        Check.call(index: index, base: base, edits: edits.map { |change| [change, @staged.hunks(change)] })
      end

      # The changes to a marked file that holds a marker on either side, and
      # the old paths among them that hold one in HEAD; when no marked file
      # changes, nothing else is read.
      def marker_changes
        changes = @staged.changes.select { |change| marked?(change) }
        return [[], []] if changes.empty?

        index_holders = @staged.index_holders
        base_holders = @staged.base_holders(changes.filter_map(&:old_path))
        edits = changes.select do |change|
          index_holders.include?(change.new_path) || base_holders.include?(change.old_path)
        end
        [edits, base_holders]
      end

      def marked?(change)
        Markers.marked?(change.old_path) || Markers.marked?(change.new_path)
      end

      def parse_each(paths)
        paths.to_h { |path| [path, Markers.parse(path, yield(path))] }
      end
    end
  end
end
