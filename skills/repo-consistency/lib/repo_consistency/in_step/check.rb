# frozen_string_literal: true

require 'set'
require_relative 'markers'

module RepoConsistency
  module InStep
    # Judges a commit from what it records: every block of a label changes
    # together, every label marks two blocks at least, and every marker reads.
    # The whole index is held to the last two once any marked file changes,
    # so a fault already there can't hide behind one that is.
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

      # The index's blocks a change touches, and the labels of every block a
      # change touches on either side. A line deleted from a block shows on
      # HEAD's side alone, and counts against the block in the index that
      # takes its place: the same label's same occurrence in the file.
      def touched(index, base, edits)
        blocks = Set.new
        labels = Set.new
        edits.each do |change, lines|
          touch(blocks, labels, lines, before: blocks_at(base, change.old_path),
                                       after: blocks_at(index, change.new_path))
        end
        [blocks, labels.merge(blocks.map(&:label))]
      end

      def touch(blocks, labels, lines, before:, after:)
        blocks.merge(after.select { |block| block.overlaps?(lines.new) })
        before.select { |block| block.overlaps?(lines.old) }.each do |block|
          labels << block.label
          counterpart = counterpart(block, before, after)
          blocks << counterpart if counterpart
        end
      end

      def blocks_at(parses, path)
        return [] if path.nil?

        parses.fetch(path, nil)&.blocks || []
      end

      def counterpart(block, before, after)
        occurrence = before.select { |other| other.label == block.label }.index(block)
        after.select { |other| other.label == block.label }[occurrence]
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

      private_class_method :touched, :touch, :blocks_at, :counterpart, :lones, :out_of_step
    end
  end
end
