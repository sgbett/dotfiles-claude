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
      # A label some of whose blocks changed while others didn't. +left+ holds
      # the blocks on HEAD's side that left the group without being removed
      # whole, which the index no longer holds to name as changed.
      OutOfStep = Struct.new(:label, :changed, :unchanged, :left, keyword_init: true)
      # The index's blocks a change touches, the labels it touches on either
      # side, and the blocks on HEAD's side that left their group.
      Touched = Struct.new(:blocks, :labels, :left, keyword_init: true) do
        def left_of(label)
          left.select { |block| block.label == label }
        end
      end

      module_function

      # The Faults, Lones and OutOfSteps of a commit, none when it is in step.
      # +index+ maps each marked file in the index holding a marker to its
      # Markers::Parse; +base+ does the same for HEAD's side of each change;
      # +edits+ pairs each StagedChanges::Change with its Hunks::Lines.
      def call(index:, base:, edits:)
        blocks = index.values.flat_map(&:blocks)
        index.values.flat_map(&:faults) + lones(blocks) + out_of_step(blocks, touched(index, base, edits))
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

        # The blocks on HEAD's side that left their group: a marker removed or
        # rewritten, and no line written into a block of their label in its
        # place.
        def left
          written = after.select { |block| block.overlaps?(lines.new) }.map(&:label)
          edited_before.select { |block| block.marker_within?(lines.old) && !written.include?(block.label) }
        end
      end

      # The index's blocks a change touches, new ones included, and the labels
      # a change inside an existing block touches on either side. A label that
      # gains a block whole and loses one whole in the same commit counts as
      # touched too, since a block moved and rewritten reads as just that.
      def touched(index, base, edits)
        sides = edits.map { |change, lines| sides(index, base, change, lines) }
        added = sides.flat_map(&:added)
        labels = Set.new(added.map(&:label) & sides.flat_map(&:removed).map(&:label))
        touched = Touched.new(blocks: Set.new(added), labels: labels, left: [])
        sides.each { |side| touch(touched, side) }
        touched
      end

      def sides(index, base, change, lines)
        added, after = blocks_at(index, change.new_path).partition { |block| block.within?(lines.new) }
        removed, before = blocks_at(base, change.old_path).partition { |block| block.within?(lines.old) }
        Sides.new(lines: lines, added: added, after: after, removed: removed, before: before)
      end

      def touch(touched, side)
        after = side.edited_after
        touched.blocks.merge(after)
        touched.labels.merge((side.edited_before + after).map(&:label))
        touched.left.concat(side.left)
      end

      def blocks_at(parses, path)
        return [] if path.nil?

        parses.fetch(path, nil)&.blocks || []
      end

      def lones(blocks)
        blocks.group_by(&:label).values.select { |group| group.length == 1 }.map { |(block)| Lone.new(block: block) }
      end

      def out_of_step(blocks, touched)
        groups = blocks.group_by(&:label)
        touched.labels.sort.filter_map do |label|
          group = groups.fetch(label, [])
          next if group.length < 2

          changed, unchanged = group.partition { |block| touched.blocks.include?(block) }
          next if unchanged.empty?

          OutOfStep.new(label: label, changed: changed, unchanged: unchanged, left: touched.left_of(label))
        end
      end

      private_class_method :touched, :sides, :touch, :blocks_at, :lones, :out_of_step
    end
  end
end
