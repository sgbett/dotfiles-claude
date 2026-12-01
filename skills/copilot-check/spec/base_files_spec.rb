# frozen_string_literal: true

require_relative 'support/script_calls'

RSpec.describe CopilotCheck::BaseFiles do
  include CopilotCheck::Testing::ScriptCalls

  def read
    described_class.read(SkillSupport::Gh.new(host: 'github.com', runner: fake_runner),
                         CopilotCheck::Testing::GateCalls::HERE, 'master')
  end

  it 'reads the rubric, then the rules sources, giving their paths and their security focus' do
    expect_rubric("## Do not flag\n")
    expect_focus("## Security focus\n\nSecrets.\n")
    files = read

    expect([files.rubric, files.rules_sources, files.focus.sources, files.focus.text])
      .to eq(["## Do not flag\n", ['CLAUDE.md'], ['CLAUDE.md'], "## Security focus\n\nSecrets."])
  end

  it 'fails as a tool on a rubric that is a directory, reading no further' do
    fake_runner.expect_call(contents_call('.github/copilot-instructions.md'),
                            stdout: as_json([{ 'path' => '.github/copilot-instructions.md/x', 'type' => 'file' }]))

    expect { read }.to raise_error(SkillSupport::UnexpectedResponse, /copilot-instructions.md is a directory/)
  end
end
