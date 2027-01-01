# frozen_string_literal: true

module SkillSupport
  # Who wrote something on GitHub: the login (nil for a deleted account), the
  # authorAssociation, which is relative to the repository it was written in,
  # and viewerDidAuthor.
  Author = Struct.new(:login, :association, :viewer_did_author, keyword_init: true) do
    # From a GraphQL node carrying author { login }, authorAssociation and
    # viewerDidAuthor.
    def self.from_node(node)
      new(login: node.dig('author', 'login'), association: node['authorAssociation'],
          viewer_did_author: node['viewerDidAuthor'])
    end
  end
end
