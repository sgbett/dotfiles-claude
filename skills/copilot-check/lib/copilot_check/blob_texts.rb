# frozen_string_literal: true

require_relative 'walk_budget'

module CopilotCheck
  # The texts of a repository's blobs, each read from GitHub once, by its
  # object id, on a WalkBudget.
  class BlobTexts
    BASE64 = 'base64'

    # +github+ is the SkillSupport::Gh for +repository+'s host.
    def initialize(github, repository, budget)
      @github = github
      @repository = repository
      @budget = budget
      @texts = {}
    end

    # The text of the blob +sha+, nil when it isn't UTF-8; read on
    # +budget+ (WalkBudget) the first time.
    def text(sha, budget)
      unless sha.is_a?(String) && SkillSupport::GitTree::OBJECT_ID.match?(sha)
        raise SkillSupport::UnexpectedResponse, "a tree of #{@repository} lists a file without a valid object id"
      end

      @texts[sha] = read(sha, budget) unless @texts.key?(sha)
      @texts[sha]
    end

    private

    def read(sha, budget)
      @budget.spend(budget)
      blob = @github.api("repos/#{@repository}/git/blobs/#{sha}")
      unless blob.is_a?(Hash) && blob['encoding'] == BASE64 && blob['content'].is_a?(String)
        raise SkillSupport::UnexpectedResponse, "a blob of #{@repository} came back without its content"
      end

      text = blob['content'].unpack1('m').force_encoding(Encoding::UTF_8)
      text if text.valid_encoding?
    end
  end
end
