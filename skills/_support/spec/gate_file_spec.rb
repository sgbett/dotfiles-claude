# frozen_string_literal: true

RSpec.describe SkillSupport::GateFile do
  let(:directory) { File.join(sandbox.work_directory, '.git', 'example-skill') }
  let(:path) { File.join(directory, 'example-gate.md') }

  def gate_file(text)
    described_class.new(text)
  end

  def write_gate_file(text)
    FileUtils.mkdir_p(directory)
    File.write(path, text)
  end

  describe '.read' do
    it 'reads the findings in the file' do
      write_gate_file("## G1: open\nAnswer: fix here\n\nA finding.\n")

      expect(described_class.read(path).findings.map(&:to_h)).to eq([{ id: 'G1', state: 'open', answer: 'fix here' }])
    end

    it 'is empty when the file, or its directory, is missing' do
      expect(described_class.read(path).findings).to be_empty
      FileUtils.mkdir_p(directory)
      expect(described_class.read(path).findings).to be_empty
    end

    it 'refuses to follow a symlink as the file' do
      target = sandbox.path('elsewhere.md')
      File.write(target, "## G1: fixed\n")
      FileUtils.mkdir_p(directory)
      File.symlink(target, path)

      expect { described_class.read(path) }.to raise_error(SkillSupport::UnsafePrivatePath, /is a symlink/)
    end
  end

  describe 'findings' do
    it 'reads each heading, with an Answer line when it is the first line after the heading' do
      text = <<~MARKDOWN
        ## G1: open

        Answer: advisory

        Text.

        ## G2: fixed
        Text first.
        Answer: advisory

        ## G3: user decided
      MARKDOWN

      expect(gate_file(text).findings.map(&:to_h)).to eq([{ id: 'G1', state: 'open', answer: 'advisory' },
                                                          { id: 'G2', state: 'fixed', answer: nil },
                                                          { id: 'G3', state: 'user decided', answer: nil }])
    end

    it 'takes headings and answers quoted in a code fence for finding text' do
      text = "## G1: open\nAnswer: fix here\n```\n## G1: fixed\n## G2: open\nAnswer: advisory\n```\n"

      expect(gate_file(text).findings.map(&:to_h)).to eq([{ id: 'G1', state: 'open', answer: 'fix here' }])
    end

    it 'reads a repeated heading as one finding, open if any says so and advisory if any answer does' do
      text = "## G1: fixed\nAnswer: advisory\n## G1: open\nAnswer: fix here\n## G1: user decided\n"

      expect(gate_file(text).findings.map(&:to_h)).to eq([{ id: 'G1', state: 'open', answer: 'advisory' }])
    end

    it 'reads a state it does not recognise as open' do
      expect(gate_file("## G1: Fixed\n## G2: done\n").findings.map(&:state)).to eq(%w[open open])
    end

    it 'gives the ids of those open' do
      expect(gate_file("## G1: fixed\n## G2: open\n## G3: user decided\n## G4: open\n").open_ids).to eq(%w[G2 G4])
    end
  end

  describe 'what a change needs' do
    let(:text) { "## G1: fixed\n```\n## G2: open\n```\n## G3: open\n## G1: user decided\n" }

    it 'gives the lines of each heading of a finding, outside code fences' do
      expect([gate_file(text).heading_lines('G1'), gate_file(text).heading_lines('G2')]).to eq([[0, 5], []])
    end

    it 'tells whether every heading of a finding gives a state' do
      expect([gate_file(text).marked?('G1', 'fixed'), gate_file("## G1: fixed\n## G1: fixed\n").marked?('G1', 'fixed')])
        .to eq([false, true])
    end

    it 'takes the lowest G<k> that neither the file nor another record of the findings holds' do
      expect([gate_file(text).next_id(%w[G2]), gate_file(text).next_id(%w[G2 G4]), gate_file('').next_id([])])
        .to eq(%w[G4 G5 G1])
    end
  end

  describe '.write' do
    it 'makes the directory 0700 and the file 0600, and reads back what it wrote' do
      described_class.write(path, "## G1: open\n")

      expect([File.stat(directory).mode & 0o777, File.stat(path).mode & 0o777]).to eq([0o700, 0o600])
      expect(described_class.read(path).findings.map(&:id)).to eq(['G1'])
    end
  end
end
