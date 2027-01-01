# frozen_string_literal: true

module Do
  # Where an issue's security gate stands, its gate file and its ledger's
  # Gate lines taken together. Each list is of G<k> ids, in order.
  class GateStatus
    # +gate_file+ is the issue's SkillSupport::GateFile and +ledger_gates+
    # its Ledger's gates.
    def initialize(gate_file, ledger_gates)
      @gate_file = gate_file
      @ledger_gates = ledger_gates
    end

    # Open in either.
    def open
      ordered(@gate_file.open_ids | open_in_ledger)
    end

    # Open in the file with no ledger line, so left part-way.
    def partial
      ordered(@gate_file.open_ids - @ledger_gates.map(&:id))
    end

    # On an open ledger line the file lacks.
    def missing
      ordered(open_in_ledger - @gate_file.findings.map(&:id))
    end

    # Open and answered advisory.
    def advisory
      open.select { |id| @gate_file.finding(id)&.answer == SkillSupport::GateFile::ADVISORY }
    end

    def to_h
      { open: open, partial: partial, missing: missing, advisory: advisory }
    end

    private

    def open_in_ledger
      @ledger_gates.select { |gate| gate.state == SkillSupport::GateState::OPEN }.map(&:id)
    end

    def ordered(ids)
      ids.uniq.sort_by { |id| Integer(id.delete_prefix('G'), 10) }
    end
  end
end
