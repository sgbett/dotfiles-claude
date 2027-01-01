# frozen_string_literal: true

module SkillSupport
  # +author+ is its Author. +head_repository+ is the nameWithOwner of the
  # repository its branch lives in, nil when GitHub gives none (a deleted
  # fork) or wasn't asked.
  PullRequest = Struct.new(:number, :author, :head_repository, keyword_init: true)
end
