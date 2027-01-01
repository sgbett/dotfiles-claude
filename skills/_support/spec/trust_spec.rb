# frozen_string_literal: true

RSpec.describe SkillSupport::Trust do
  include SkillSupport::Testing::Authors

  def verdict(author, associations)
    result = described_class.new(viewer: 'example-viewer', associations: associations).here(author)
    [result.trusted, result.reason]
  end

  it 'trusts the associations it is given and no other' do
    expect(%w[OWNER MEMBER COLLABORATOR].map { |association| verdict(author(association: association), %w[OWNER]) })
      .to eq([[true, :trusted_association], [false, :untrusted_association], [false, :untrusted_association]])
  end

  it 'trusts only the viewer with no association given, by viewerDidAuthor or, without it, by login' do
    expect([verdict(author('someone', viewer: true), []), verdict(author('Example-Viewer', viewer: nil), [])])
      .to eq([[true, :viewer], [true, :viewer]])
    described_class::ASSOCIATIONS.each do |association|
      expect(verdict(author(association: association), [])).to eq([false, :untrusted_association]), association
    end
  end

  it 'fails closed on a deleted author, and on an association GitHub does not have, even one it is given' do
    expect([verdict(author(nil, association: 'OWNER', viewer: true), %w[OWNER]),
            verdict(author(association: 'ADMIN'), %w[ADMIN]), verdict(author(association: nil), [nil])])
      .to eq([[false, :no_author], [false, :unknown_association], [false, :unknown_association]])
  end
end
