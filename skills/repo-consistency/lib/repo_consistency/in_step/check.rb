# frozen_string_literal: true

require 'set'
require_relative 'markers'

module RepoConsistency
  module InStep
    # Judges a commit from what it records: every block of a label changes
    # together, every label marks two blocks at least, and every marker reads.
    # A block added or removed whole joins or leaves its label's group without
    # changing the others, as does one whose text is new to its file while
    # every block of its label there keeps its own; a block that leaves any
    # other way changes its label. The whole index is held to the last two
    # once any marked file changes, so a fault already there can't hide
    # behind one that is.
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

      # One label's blocks in one changed file, on each side, less those the
      # change adds or removes whole. They are told apart by their text, not
      # by which lines the diff touched: git may align a marker of one block
      # with another's, so a block whose text survives would read as changed,
      # and a block can drop out of the parse, as one wrapped in a code fence
      # does, with none of its lines changed.
      Label = Struct.new(:name, :lines, :before, :after, :faulted, keyword_init: true) do
        # Whether the change touches the label: a block gone, or, where a
        # fault stopped HEAD's side being read (+faulted+), a block whose text
        # is new, as it may be one past the fault that the change edited.
        def touched?
          !gone.empty? || (faulted && !changed.empty?)
        end

        # The blocks on HEAD's side whose text the index no longer holds here,
        # under this label: each changed or left the group, and either one
        # changes the label.
        def gone
          unmatched(before, after)
        end

        # The blocks in the index whose text HEAD's side didn't hold here.
        # With nothing gone, every one of them joins the group.
        def changed
          unmatched(after, before)
        end

        # The blocks gone in excess of those changed, which left the group.
        # Which ones the counts alone can't say, so a block whose marker the
        # change rewrote, then one no changed line touched, is taken first.
        def left
          excess = gone.length - changed.length
          return [] unless excess.positive?

          gone.each_with_index.sort_by { |block, position| [leaving_rank(block), position] }
              .first(excess).map(&:first)
        end

        private

        def unmatched(blocks, others)
          pool = others.map(&:text).tally
          blocks.reject do |block|
            next false unless pool.fetch(block.text, 0).positive?

            pool[block.text] -= 1
          end
        end

        def leaving_rank(block)
          return 0 if block.marker_within?(lines.old)

          block.overlaps?(lines.old) ? 2 : 1
        end
      end

      # One change's blocks added or removed whole, and the rest by label.
      Sides = Struct.new(:added, :removed, :labels, keyword_init: true)

      # The index's blocks a change touches, new ones included, and the labels
      # a change to an existing block touches. A label that loses a block
      # whole and gains one in the same commit, whole or with new text,
      # counts as touched too, since a block moved and rewritten reads as
      # just that, whichever lines the diff happens to keep. Where a fault
      # stopped HEAD's side of a changed file being read, what it lost can't
      # be seen, so every label that gains a block counts as touched.
      def touched(index, base, edits)
        sides = edits.map { |change, lines| sides(index, base, change, lines) }
        added = sides.flat_map(&:added)
        gained = added + sides.flat_map(&:labels).flat_map(&:changed)
        touched = Touched.new(blocks: Set.new(added), labels: lost_and_gained(gained, sides, base, edits), left: [])
        sides.flat_map(&:labels).each { |label| touch(touched, label) }
        touched
      end

      def lost_and_gained(gained, sides, base, edits)
        return Set.new(gained.map(&:label)) if edits.any? { |change, _lines| faulted?(base, change.old_path) }

        Set.new(gained.map(&:label) & sides.flat_map(&:removed).map(&:label))
      end

      def sides(index, base, change, lines)
        added, after = blocks_at(index, change.new_path).partition { |block| block.within?(lines.new) }
        removed, before = blocks_at(base, change.old_path).partition { |block| block.removed_by?(lines.old) }
        Sides.new(added: added, removed: removed, labels: labels(lines, before, after, faulted?(base, change.old_path)))
      end

      def faulted?(parses, path)
        parses.fetch(path, nil)&.faults&.any? || false
      end

      def labels(lines, before, after, faulted)
        before_by = before.group_by(&:label)
        after_by = after.group_by(&:label)
        (before_by.keys | after_by.keys).map do |name|
          Label.new(name: name, lines: lines, before: before_by.fetch(name, []), after: after_by.fetch(name, []),
                    faulted: faulted)
        end
      end

      def touch(touched, label)
        touched.blocks.merge(label.changed)
        touched.labels << label.name if label.touched?
        touched.left.concat(label.left)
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

      private_class_method :touched, :lost_and_gained, :sides, :faulted?, :labels, :touch,
                           :blocks_at, :lones, :out_of_step
    end
  end
end
