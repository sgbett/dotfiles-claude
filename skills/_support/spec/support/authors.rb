# frozen_string_literal: true

module SkillSupport
  module Testing
    # Builds the Authors whose trust a spec judges.
    module Authors
      def author(login = 'example-author', association: 'NONE', viewer: false)
        SkillSupport::Author.new(login: login, association: association, viewer_did_author: viewer)
      end
    end
  end
end
