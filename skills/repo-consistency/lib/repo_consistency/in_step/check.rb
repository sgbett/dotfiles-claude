# frozen_string_literal: true

require_relative 'markers'

module RepoConsistency
  module InStep
    # Judges a commit from its marked blocks' texts, as HEAD and the index hold
    # them, never from a diff: git aligns a diff as it likes, so which lines it
    # says changed can't tell which block did.
    #
    # Each changed file's blocks in the index are matched by text against its
    # blocks in HEAD: a match is unchanged, an index block left over is new,
    # a HEAD block left over is lost. Every block of an unchanged file is
    # unchanged. A label stays in step when every block of it changes, or
    # none does, or blocks only join it, or only leave it whole. So, while
    # any block of a label is unchanged, the commit fails when a file both
    # loses and gains a block of it, as one was rewritten there; when it
    # gains one whose text no file lost and loses one whose text no file
    # gained, as one was rewritten on its way between files; and when a block
    # it loses leaves its content in the file, outside the blocks still
    # marked there, as one whose markers were removed or fenced does. Every
    # label must also mark two blocks at least, and every marker read.
    module Check
      # A label that marks one block only.
      Lone = Struct.new(:block, keyword_init: true)
      # A label some of whose blocks changed while others didn't. +left+ holds
      # the blocks on HEAD's side that left the group with their content kept,
      # which the index no longer holds to name as changed.
      OutOfStep = Struct.new(:label, :changed, :unchanged, :left, keyword_init: true)

      # The commit's blocks sorted by what happened to them in their file:
      # +rewritten+ holds those lost from a file that gained one of their label.
      Blocks = Struct.new(:unchanged, :new, :lost, :left, :rewritten, keyword_init: true) do
        def self.none(unchanged: [])
          new(unchanged: unchanged, new: [], lost: [], left: [], rewritten: [])
        end

        def +(other)
          Blocks.new(**to_h.merge(other.to_h) { |_key, mine, theirs| mine + theirs })
        end

        def of(label)
          Blocks.new(**to_h.transform_values { |blocks| blocks.select { |block| block.label == label } })
        end
      end

      module_function

      # The Faults, Lones and OutOfSteps of a commit, none when it is in step.
      # +index+ maps each marked file in the index holding a marker to its
      # Markers::Parse; +base+ does the same for HEAD's side of each changed
      # file that held one; +changes+ are the StagedChanges::Change of every
      # changed marked file holding a marker on either side; +kept+ maps each
      # path of +base+ to the index's bytes at its path there, empty if none.
      # Where a fault stopped HEAD's side of a changed file being read, what
      # it lost can't be seen, so a block that joins counts as a change.
      def call(index:, base:, changes:, kept:)
        blocks = index.values.flat_map(&:blocks)
        index.values.flat_map(&:faults) + lones(blocks) + out_of_step(blocks, base, sort(index, base, changes, kept))
      end

      def out_of_step(blocks, base, sorted)
        faulted = base.values.any? { |parse| parse.faults.any? }
        blocks.map(&:label).uniq.sort.filter_map { |label| judge(label, sorted.of(label), faulted) }
      end

      def sort(index, base, changes, kept)
        untouched = index.except(*changes.map(&:new_path)).values.flat_map(&:blocks)
        changes.sum(Blocks.none(unchanged: untouched)) do |change|
          after = blocks_at(index, change.new_path)
          in_file(blocks_at(base, change.old_path), after, unmarked(kept.fetch(change.old_path, ''), after))
        end
      end

      def blocks_at(parses, path)
        parses.fetch(path, nil)&.blocks || []
      end

      def in_file(before, after, unmarked)
        new = unmatched(after, before)
        lost = unmatched(before, after)
        Blocks.new(unchanged: after - new, new: new, lost: lost,
                   left: lost.select { |block| content_kept?(block, unmarked) },
                   rewritten: lost.select { |block| new.any? { |each| each.label == block.label } })
      end

      def unmarked(text, blocks)
        text.b.lines.reject.with_index(1) do |_line, number|
          blocks.any? { |block| number.between?(block.first_line, block.last_line) }
        end.join
      end

      def judge(label, blocks, faulted)
        return if blocks.unchanged.length + blocks.new.length < 2 || !out_of_step?(blocks, faulted)

        OutOfStep.new(label: label, changed: blocks.new, unchanged: blocks.unchanged, left: blocks.left)
      end

      def out_of_step?(blocks, faulted)
        return false if blocks.unchanged.empty?

        joined = unmatched(blocks.new, blocks.lost)
        blocks.left.any? || blocks.rewritten.any? ||
          (joined.any? && (faulted || unmatched(blocks.lost, blocks.new).any?))
      end

      # The +blocks+ left once each of +others+ has taken one with its text.
      def unmatched(blocks, others)
        pool = others.map(&:text).tally
        blocks.reject do |block|
          next false unless pool.fetch(block.text, 0).positive?

          pool[block.text] -= 1
        end
      end

      # Whether +text+ holds the block's content, from the start of a line;
      # an empty block's markers stand in for it.
      def content_kept?(block, text)
        trace = block.content.empty? ? block.text : block.content
        "\n#{text}".b.include?("\n#{trace}".b)
      end

      def lones(blocks)
        blocks.group_by(&:label).values.select { |group| group.length == 1 }.map { |(block)| Lone.new(block: block) }
      end

      private_class_method :out_of_step, :sort, :blocks_at, :in_file, :unmarked, :judge, :out_of_step?, :unmatched,
                           :content_kept?, :lones
    end
  end
end
