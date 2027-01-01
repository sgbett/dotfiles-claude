# frozen_string_literal: true

require_relative 'gate_state'
require_relative 'markdown'
require_relative 'private_file'

module SkillSupport
  # The local record of the security gate's findings on one thing a skill
  # works on, kept among its LocalRecords, where no commit or push can carry
  # it. Each finding reads
  #
  #   ## G<k>: <open | fixed | user decided>
  #   Answer: <fix here | advisory>
  #
  #   <the finding as reported>
  #
  # The Answer line is optional and, when present, the first non-blank line
  # after its heading. Headings and Answer lines inside fenced code blocks
  # are finding text. A heading repeated for one G<k> makes one finding,
  # open if any heading says so and advisory if any answer does. Finding
  # text is never read out: until it's fixed, it describes a live flaw.
  # GateEdits makes the text of a change, which .write puts in place.
  class GateFile
    SUFFIX = '-gate.md'
    HEADING = /\A## (?<id>G[1-9][0-9]*):(?<state>.*)\z/
    ANSWER = /\AAnswer: (?<answer>fix here|advisory)[ \t]*\z/
    ADVISORY = 'advisory'

    Finding = Struct.new(:id, :state, :answer, keyword_init: true)

    attr_reader :text

    # The gate file at +path+, or an empty one when there is none.
    def self.read(path)
      new(PrivateFile.read(path) || '')
    end

    # Puts +text+ in place as the gate file at +path+: the directory 0700, the
    # file 0600, never through a symlink.
    def self.write(path, text)
      PrivateFile.write(path, text)
    end

    def initialize(text)
      @text = text
      @findings = {}
      @headings = {}
      awaiting_answer = nil
      Markdown.lines_with_fences(text).each_with_index do |(line, fenced), index|
        awaiting_answer = read_line(line, index, awaiting_answer) unless fenced
      end
    end

    def findings
      @findings.values
    end

    def open_ids
      findings.select { |finding| finding.state == GateState::OPEN }.map(&:id)
    end

    # The finding +id+ names, or nil.
    def finding(id)
      @findings[id]
    end

    # The indices among the text's lines of finding +id+'s headings.
    def heading_lines(id)
      @headings.fetch(id, []).map(&:first)
    end

    # Whether every heading of finding +id+ gives +state+.
    def marked?(id, state)
      @headings.fetch(id, []).all? { |_index, heading_state| heading_state == state }
    end

    # The lowest G<k> that neither this file nor +used_elsewhere+, the G<k>
    # ids in any other record of the findings, holds.
    def next_id(used_elsewhere)
      used = @findings.keys | used_elsewhere
      number = 1
      number += 1 while used.include?("G#{number}")
      "G#{number}"
    end

    private

    # Reads one line outside a fence, given the finding still awaiting its
    # answer line, and returns the one awaiting it after.
    def read_line(line, index, awaiting_answer)
      heading = HEADING.match(line)
      return note_heading(heading[:id], GateState.parse(heading[:state]), index) if heading
      return awaiting_answer if awaiting_answer.nil? || line.strip.empty?

      note_answer(awaiting_answer, ANSWER.match(line))
      nil
    end

    def note_heading(id, state, index)
      (@headings[id] ||= []) << [index, state]
      finding = @findings[id] ||= Finding.new(id: id, state: state)
      finding.state = state if state == GateState::OPEN
      finding
    end

    def note_answer(finding, answer)
      return if answer.nil? || finding.answer == ADVISORY

      finding.answer = answer[:answer]
    end
  end
end
