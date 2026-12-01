# frozen_string_literal: true

require_relative 'tree_entry'

module SkillSupport
  # Lists a git tree of a repository through GitHub's trees API, which can
  # cut a listing off, as it does a large repository's whole tree.
  class GitTree
    # A git object id, SHA-1 or SHA-256, as the API gives one: an id from
    # GitHub goes into an API path only once it matches.
    OBJECT_ID = /\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/

    # +github+ is the Gh for the repository's host; +repository+ its
    # "owner/repo".
    def initialize(github, repository)
      @github = github
      @repository = Identifiers.repository!(repository)
    end

    # The entries (TreeEntry) of the tree +reference+ names, a branch as one
    # path segment (Gh.path_segment) or an object id, each under its path
    # from that tree, every level of it when +recursive+; nil when GitHub
    # cuts the listing off. Raises UnexpectedResponse for an answer that
    # isn't a list of entries.
    def entries(reference, recursive: false)
      fields = recursive ? { 'recursive' => '1' } : {}
      answer = @github.api("repos/#{@repository}/git/trees/#{reference}", fields: fields)
      entries = answer['tree'] if answer.is_a?(Hash)
      unless entries.is_a?(Array) && entries.all? { |entry| TreeEntry.valid?(entry) }
        raise UnexpectedResponse, "a tree of #{@repository} is not a list of entries"
      end

      entries unless answer['truncated'] == true
    end
  end
end
