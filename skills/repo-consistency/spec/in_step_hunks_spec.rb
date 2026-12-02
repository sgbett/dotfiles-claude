# frozen_string_literal: true

require_relative '../lib/repo_consistency/in_step/hunks'

RSpec.describe RepoConsistency::InStep::Hunks do
  let(:header) { "diff --git a/a.md b/a.md\nindex 1111111..2222222 100644\n--- a/a.md\n+++ b/a.md\n" }

  def lines(diff)
    described_class.parse(diff).to_h
  end

  it "reads each hunk's lines on both sides, a left-out count being one" do
    diff = "#{header}@@ -3 +3 @@ heading\n-old\n+new\n@@ -10,2 +10,3 @@\n-a\n-b\n+c\n+d\n+e\n"

    expect(lines(diff)).to eq(old: [3..3, 10..11], new: [3..3, 10..12], deleted_after: [])
  end

  it 'gives a pure deletion lines on the old side only, with the new line it stood after, and a pure addition ' \
     'lines on the new side only' do
    diff = "#{header}@@ -5,2 +4,0 @@\n-gone\n-gone\n@@ -9,0 +8,2 @@\n+added\n+added\n@@ -1 +0,0 @@\n-top\n"

    expect(lines(diff)).to eq(old: [5..6, 1..1], new: [8..9], deleted_after: [4, 0])
  end

  it 'reads a content line that looks like a header as content' do
    diff = "#{header}@@ -1 +1 @@\n-@@ -1 +1 @@\n+diff --git a/x b/x\n"

    expect(lines(diff)).to eq(old: [1..1], new: [1..1], deleted_after: [])
  end

  it 'reads no output, a rename alone, as no line changed' do
    expect(lines('')).to eq(old: [], new: [], deleted_after: [])
  end

  it 'reads a type change, printed as the old entry deleted and the new one added under one path, as both' do
    diff = "diff --git a/a.md b/a.md\ndeleted file mode 100644\n--- a/a.md\n+++ /dev/null\n@@ -1,5 +0,0 @@\n" \
           "-a\n-b\n-c\n-d\n-e\ndiff --git a/a.md b/a.md\nnew file mode 120000\n--- /dev/null\n+++ b/a.md\n" \
           "@@ -0,0 +1 @@\n+target.md\n\\ No newline at end of file\n"

    expect(lines(diff)).to eq(old: [1..5], new: [1..1], deleted_after: [0])
  end

  it 'refuses output covering more than one file, or a hunk header it cannot read' do
    expect { described_class.parse("#{header}#{header.gsub('a.md', 'b.md')}") }
      .to raise_error(RepoConsistency::InStep::UnexpectedOutput, /more than one file/)
    expect { described_class.parse("#{header}@@ -x +1 @@\n") }
      .to raise_error(RepoConsistency::InStep::UnexpectedOutput, /hunk header/)
  end
end
