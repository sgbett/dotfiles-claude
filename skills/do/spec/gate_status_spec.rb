# frozen_string_literal: true

require_relative '../lib/do/gate_status'
require_relative '../lib/do/ledger'

RSpec.describe Do::GateStatus do
  def gate_status(text, *ledger_lines)
    gates = ledger_lines.map { |id, state| Do::Ledger::Gate.new(id: id, state: state) }
    described_class.new(SkillSupport::GateFile.new(text), gates)
  end

  it 'counts a finding open while the file or the ledger says so' do
    expect(gate_status("## G1: open\n## G2: fixed\n## G3: fixed\n", %w[G1 open], %w[G2 open], %w[G3 fixed]).open)
      .to eq(%w[G1 G2])
  end

  it 'lists an open finding answered advisory' do
    status = gate_status("## G2: open\nAnswer: advisory\n## G1: open\nAnswer: fix here\n", %w[G1 open])

    expect(status.to_h).to include(open: %w[G1 G2], advisory: ['G2'])
  end

  it 'lists an open ledger line the file lacks, and every one when there is no file' do
    expect(gate_status("## G1: open\n", %w[G1 open], %w[G2 open], %w[G3 fixed]).missing).to eq(['G2'])
    expect(gate_status('', %w[G1 open], %w[G10 open], %w[G2 open]).missing).to eq(%w[G1 G2 G10])
  end

  it 'lists an open finding the ledger has no line for as left part-way' do
    expect(gate_status("## G1: open\n## G2: open\n## G3: fixed\n", %w[G1 open]).partial).to eq(['G2'])
  end
end
