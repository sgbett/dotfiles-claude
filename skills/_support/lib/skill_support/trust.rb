# frozen_string_literal: true

module SkillSupport
  # Whether to trust what was written in this repository, by its Author: the
  # viewer (the authenticated user) is trusted, and so is an author with an
  # authorAssociation the skill trusts. Whatever it can't establish counts
  # against trust.
  class Trust
    Verdict = Struct.new(:trusted, :reason, keyword_init: true)

    # GitHub's CommentAuthorAssociation values; any other is unknown.
    ASSOCIATIONS = %w[COLLABORATOR CONTRIBUTOR FIRST_TIMER FIRST_TIME_CONTRIBUTOR MANNEQUIN MEMBER NONE OWNER].freeze

    # +viewer+ is the authenticated user's login; +associations+ those
    # trusted in this repository.
    def initialize(viewer:, associations:)
      @viewer = viewer
      @associations = associations
    end

    def here(author)
      identity(author) || association(author, @associations)
    end

    private

    # The verdict the author's identity settles alone, or nil.
    def identity(author)
      return untrusted(:no_author) if author.login.nil?

      Verdict.new(trusted: true, reason: :viewer) if viewer?(author)
    end

    def association(author, trusted)
      return untrusted(:unknown_association) unless ASSOCIATIONS.include?(author.association)
      return untrusted(:untrusted_association) unless trusted.include?(author.association)

      Verdict.new(trusted: true, reason: :trusted_association)
    end

    # viewerDidAuthor is GitHub's own answer; comparing logins is the
    # fallback for when it is missing.
    def viewer?(author)
      return author.viewer_did_author if [true, false].include?(author.viewer_did_author)

      !@viewer.nil? && author.login.casecmp?(@viewer)
    end

    def untrusted(reason)
      Verdict.new(trusted: false, reason: reason)
    end
  end
end
