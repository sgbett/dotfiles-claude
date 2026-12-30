# frozen_string_literal: true

module Do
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

  Repository = Struct.new(:name_with_owner, :owner, :visibility, keyword_init: true) do
    # From a GraphQL node carrying nameWithOwner, visibility and
    # owner { login }.
    def self.from_node(node)
      name = node['nameWithOwner'] if node.is_a?(Hash)
      owner = node.dig('owner', 'login') if node.is_a?(Hash)
      raise SkillSupport::UnexpectedResponse, 'the issue query returned a nameless repository' unless name && owner

      new(name_with_owner: name, owner: owner, visibility: node['visibility'])
    end

    # GitHub compares owner and repository names ignoring case.
    def same_as?(other)
      name_with_owner.casecmp?(other.name_with_owner)
    end

    def same_owner_as?(other)
      owner.casecmp?(other.owner)
    end
  end

  # Everyone who changed an issue's body (userContentEdits) or title
  # (RenamedTitleEvent), nil for a deleted account, and whether both lists
  # came back whole.
  Edits = Struct.new(:logins, :complete, keyword_init: true)

  # The issue, its parent or a sub-issue. The title and +labels+, its label
  # names, are GitHub text. A sub-issue's alone carries +open_blockers+, the
  # count of the open issues it is blocked by, and +open_sub_issues+, the
  # count of its own sub-issues that are open; both are nil on the issue's
  # and its parent's.
  IssueRecord = Struct.new(:id, :number, :title, :state, :author, :repository, :edits, :labels, :open_blockers,
                           :open_sub_issues, keyword_init: true) do
    # A state GitHub didn't give counts as open.
    def self.open_state?(state)
      state != 'CLOSED'
    end

    def open?
      self.class.open_state?(state)
    end
  end

  # An issue the issue is blocked by: only what names it, as nothing of it
  # is quoted.
  Blocker = Struct.new(:number, :state, :repository, keyword_init: true)

  # An issue somewhere above the issue's parent: what names it, and its
  # label names, which are GitHub text.
  Ancestor = Struct.new(:number, :repository, :labels, keyword_init: true)

  # A comment on the issue. The body is GitHub text.
  Comment = Struct.new(:id, :database_id, :author, :body, keyword_init: true)

  Label = Struct.new(:id, :name, keyword_init: true) do
    # From a GraphQL node carrying name and, where the query asks for it, id.
    # A nameless one could be any label, discovery included, so it is an
    # error rather than skipped.
    def self.from_node(node)
      name = node['name'] if node.is_a?(Hash)
      return new(id: node['id'], name: name) if name.is_a?(String)

      raise SkillSupport::UnexpectedResponse, 'the issue query returned a label without a name'
    end

    # The names of the labels of +issue+, a GraphQL node. A cut-off list
    # could hide the discovery label, and an issue holds at most 100 labels,
    # so one page is the whole list.
    def self.names(issue)
      SkillSupport::Pagination.ensure_complete!(issue, 'labels').fetch('nodes').map { |node| from_node(node).name }
    end
  end

  # +head_repository+ is the nameWithOwner of the repository its branch
  # lives in, nil when GitHub gives none (a deleted fork) or wasn't asked.
  PullRequest = Struct.new(:number, :author, :head_repository, keyword_init: true)
  Branch = Struct.new(:name, :pull_requests, keyword_init: true)
end
