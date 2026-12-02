# frozen_string_literal: true

require 'set'
require_relative 'markers'

module RepoConsistency
  module InStep
    # Judges a commit from what it records: every block of a label changes
    # together, every label marks two blocks at least, and every marker reads.
    # A block added or removed whole joins or leaves its label's group without
    # changing the others. The whole index is held to the last two once any
    # marked file changes, so a fault already there can't hide behind one
    # that is.
    module Check
      # A label that marks one block only.
      Lone = Struct.new(:block, keyword_init: true)
      # A label some of whose blocks changed while others didn't.
      OutOfStep = Struct.new(:label, :changed, :unchanged, keyword_init: true)

      module_function

      # The Faults, Lones and OutOfSteps of a commit, none when it is in step.
      # +index+ maps each marked file in the index holding a marker to its
      # Markers::Parse; +base+ does the same for HEAD's side of each change;
      # +edits+ pairs each StagedChanges::Change with its Hunks::Lines.
      def call(index:, base:, edits:)
        blocks = index.values.flat_map(&:blocks)
        touched_blocks, touched_labels = touched(index, base, edits)
        index.values.flat_map(&:faults) + lones(blocks) + out_of_step(blocks, touched_blocks, touched_labels)
      end

      # One change's blocks on each side, those it adds or removes whole set
      # apart from the rest.
      Sides = Struct.new(:lines, :added, :after, :removed, :before, keyword_init: true) do
        # The blocks on HEAD's side a change inside them touches.
        def edited_before
          before.select { |block| block.overlaps?(lines.old) }
        end

        # The blocks in the index a change inside them touches: lines written
        # within them, or a deletion whose gap falls between their markers. A
        # deletion shows on HEAD's side alone, so it is matched to a block by
        # where its gap lands rather than by which of its label's blocks it
        # was in: a block that leaves the file would shift that count onto
        # the next. A gap in no block credits none, so the check fails closed.
        def edited_after
          after.select do |block|
            block.overlaps?(lines.new) || lines.deleted_after.any? { |line| block.encloses_gap_after?(line) }
          end
        end
      end

      # The index's blocks a change touches, new ones included, and the labels
      # a change inside an existing block touches on either side. A label that
      # gains a block whole and loses one whole in the same commit counts as
      # touched too, since a block moved and rewritten reads as just that.
      def touched(index, base, edits)
        sides = edits.map { |change, lines| sides(index, base, change, lines) }
        added = sides.flat_map(&:added)
        blocks = Set.new(added)
        labels = Set.new(added.map(&:label) & sides.flat_map(&:removed).map(&:label))
        sides.each { |side| touch(blocks, labels, side) }
        [blocks, labels]
      end

      def sides(index, base, change, lines)
        added, after = blocks_at(index, change.new_path).partition { |block| block.within?(lines.new) }
        removed, before = blocks_at(base, change.old_path).partition { |block| block.within?(lines.old) }
        Sides.new(lines: lines, added: added, after: after, removed: removed, before: before)
      end

      def touch(blocks, labels, side)
        after = side.edited_after
        blocks.merge(after)
        labels.merge((side.edited_before + after).map(&:label))
      end

      def blocks_at(parses, path)
        return [] if path.nil?

        parses.fetch(path, nil)&.blocks || []
      end

      def lones(blocks)
        blocks.group_by(&:label).values.select { |group| group.length == 1 }.map { |(block)| Lone.new(block: block) }
      end

      def out_of_step(blocks, touched_blocks, touched_labels)
        groups = blocks.group_by(&:label)
        touched_labels.sort.filter_map do |label|
          group = groups.fetch(label, [])
          next if group.length < 2

          changed, unchanged = group.partition { |block| touched_blocks.include?(block) }
          OutOfStep.new(label: label, changed: changed, unchanged: unchanged) unless unchanged.empty?
        end
      end

      private_class_method :touched, :sides, :touch, :blocks_at, :lones, :out_of_step
    end
  end
end
