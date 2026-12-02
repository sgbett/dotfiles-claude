# frozen_string_literal: true

module RepoConsistency
  module InStep
    # git printed something this hook can't read as it expects, so it can't
    # tell whether the commit is in step.
    class UnexpectedOutput < SkillSupport::Error; end

    # The lines one file's `git diff -U0` changes: on the old side, those
    # removed or replaced; on the new side, those added or replacing them. A
    # pure deletion has lines on the old side only.
    module Hunks
      HEADER = /\A@@ -(?<old_start>\d+)(?:,(?<old_count>\d+))? \+(?<new_start>\d+)(?:,(?<new_count>\d+))? @@/
      FILE_HEADER = 'diff --git '

      Lines = Struct.new(:old, :new, keyword_init: true)

      module_function

      # The Lines of +diff+, which must cover one file at most: every line of a
      # patch's content starts with a sign, a space or a backslash, so only a
      # header can start with either prefix.
      def parse(diff)
        lines = diff.to_s.each_line(chomp: true).to_a
        raise UnexpectedOutput, 'git diff printed more than one file' if lines.count { file_header?(_1) } > 1

        ranges = lines.select { |line| line.start_with?('@@') }.map { |line| hunk(line) }
        Lines.new(old: ranges.filter_map(&:first), new: ranges.filter_map(&:last))
      end

      def file_header?(line)
        line.start_with?(FILE_HEADER)
      end

      def hunk(line)
        match = HEADER.match(line) or raise UnexpectedOutput, 'git diff printed a hunk header this hook cannot read'

        [range(match[:old_start], match[:old_count]), range(match[:new_start], match[:new_count])]
      end

      # A count git leaves out is one; a count of zero is no line at all.
      def range(start, count)
        count = count.nil? ? 1 : Integer(count, 10)
        return if count.zero?

        first = Integer(start, 10)
        first..(first + count - 1)
      end

      private_class_method :file_header?, :hunk, :range
    end
  end
end
