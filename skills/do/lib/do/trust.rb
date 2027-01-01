# frozen_string_literal: true

module Do
  # The Trust rule of /do's SKILL.md. Trusted means the viewer (the
  # authenticated user) or an authorAssociation of OWNER, MEMBER or
  # COLLABORATOR. For a parent or sub-issue in another repository, whose
  # authorAssociation is relative to that repository, only the viewer, or
  # OWNER or MEMBER when both repositories share an owner, counts, and only
  # if nobody but its author has edited its body or title. Whatever it can't
  # establish counts against trust.
  class Trust < SkillSupport::Trust
    TRUSTED_HERE = %w[OWNER MEMBER COLLABORATOR].freeze
    TRUSTED_ELSEWHERE = %w[OWNER MEMBER].freeze

    # +viewer+ is the authenticated user's login; +home+ is this repository,
    # the issue's.
    def initialize(viewer:, home:)
      super(viewer: viewer, associations: TRUSTED_HERE)
      @home = home
    end

    # For the issue's parent or one of its sub-issues, in any repository.
    def issue(record)
      return here(record.author) if record.repository.same_as?(@home)

      verdict = identity(record.author) || elsewhere(record)
      verdict.trusted ? (edits(record) || verdict) : verdict
    end

    private

    def elsewhere(record)
      return untrusted(:different_owner) unless record.repository.same_owner_as?(@home)

      association(record.author, TRUSTED_ELSEWHERE)
    end

    # nil when nobody but the author edited the body or title.
    def edits(record)
      logins = record.edits.logins
      return untrusted(:edits_unknown) unless record.edits.complete && logins.none?(&:nil?)

      untrusted(:edited_by_others) unless logins.all? { |login| login.casecmp?(record.author.login) }
    end
  end
end
