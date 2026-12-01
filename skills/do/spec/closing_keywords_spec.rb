# frozen_string_literal: true

require_relative '../lib/do/closing_keywords'
require_relative 'support/records'

RSpec.describe Do::ClosingKeywords do
  include Do::Testing::Records

  let(:here) { issue_record(number: 24) }
  let(:elsewhere) { issue_record(number: 5, repository: repository('example-owner/upstream')) }

  def reference?(body, record = here)
    described_class.reference?(body, record, home: home, host: 'github.com')
  end

  it 'finds every keyword, in any case, with or without a colon, before #N, owner/repo#N or the URL' do
    %w[close closes closed fix fixes fixed resolve resolves resolved].each do |keyword|
      ["#{keyword} #24", "#{keyword.upcase}: example-owner/example-repo#24",
       "#{keyword.capitalize}:\thttps://github.com/Example-Owner/example-repo/issues/24"].each do |body|
        expect(reference?("Summary\n\n#{body}.\n")).to be(true), body
      end
    end
  end

  it 'over-matches inside code and after negation, as a false match only reports an issue as still closing' do
    expect([reference?("`Fixes #24`\n"), reference?("Doesn't close #24\n")]).to eq([true, true])
  end

  it 'misses another number, another issue of that number, a missing keyword, and #N for one elsewhere' do
    ['Fixes #240', 'Fixes #2', 'Fixes example-owner/other#24', 'See #24', 'prefixes #24', 'Fixes #5'].zip(
      [here, here, here, here, here, elsewhere]
    ).each { |body, record| expect(reference?(body, record)).to be(false), body }
  end

  it 'finds one elsewhere by its own repository and its URL' do
    expect([reference?('Closes example-owner/upstream#5', elsewhere),
            reference?('Fixes https://github.com/example-owner/upstream/issues/5', elsewhere)]).to eq([true, true])
  end
end
