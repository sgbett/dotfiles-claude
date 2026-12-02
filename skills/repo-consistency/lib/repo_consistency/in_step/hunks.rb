# frozen_string_literal: true

module RepoConsistency
  module InStep
    # git printed something this hook can't read as it expects, so it can't
    # tell whether the commit is in step.
    class UnexpectedOutput < SkillSupport::Error; end

    # The lines one file's `git diff -U0` changes: on the old side, those
    # removed or replaced; on the new side, those added or replacing them. A
    # pure deletion has lines on the old side only, and +deleted_after+ holds
    # the new side's line each one's lines stood after, 0 for the file's top.
    module Hunks
      HEADER = /\A@@ -(?<old_start>\d+)(?:,(?<old_count>\d+))? \+(?<new_start>\d+)(?:,(?<new_count>\d+))? @@/
      FILE_HEADER = 'diff --git '

      Lines = Struct.new(:old, :new, :deleted_after, keyword_init: true)
      Hunk = Struct.new(:old, :new, :deleted_after)

      module_function

      # The Lines of +diff+, which must cover one path at most: every line of
      # a patch's content starts with a sign, a space or a backslash, so only
      # a header can start with either prefix. A path whose type changes, such
      # as a file becoming a symlink, prints two headers alike, the old entry
      # deleted and the new one added, and reads as both.
      def parse(diff)
        lines = diff.to_s.each_line(chomp: true).to_a
        one_path(lines)
        hunks = lines.select { |line| line.start_with?('@@') }.map { |line| hunk(line) }
        Lines.new(old: hunks.filter_map(&:old), new: hunks.filter_map(&:new),
                  deleted_after: hunks.filter_map(&:deleted_after))
      end

      def one_path(lines)
        headers = lines.select { |line| line.start_with?(FILE_HEADER) }
        raise UnexpectedOutput, 'git diff printed more than one file' if headers.uniq.size > 1
      end

      def hunk(line)
        match = HEADER.match(line) or raise UnexpectedOutput, 'git diff printed a hunk header this hook cannot read'

        Hunk.new(range(match[:old_start], match[:old_count]), range(match[:new_start], match[:new_count]),
                 deleted_after(match))
      end

      # A count git leaves out is one; a count of zero is no line at all.
      def range(start, count)
        lines = line_count(count)
        return if lines.zero?

        first = Integer(start, 10)
        first..(first + lines - 1)
      end

      # With no line on the new side, git gives as its start the line before
      # the gap the deletion left.
      def deleted_after(match)
        Integer(match[:new_start], 10) if line_count(match[:new_count]).zero?
      end

      def line_count(count)
        count.nil? ? 1 : Integer(count, 10)
      end

      private_class_method :one_path, :hunk, :range, :deleted_after, :line_count
    end
  end
end
