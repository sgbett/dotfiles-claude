# frozen_string_literal: true

require_relative 'import_targets'
require_relative 'protected_paths'

module CopilotCheck
  # A base commit's tree as ImportWalk goes through it: the files a path
  # names, following symlinks, with every path on the way protected, and
  # each file's text, read from GitHub as a blob once, at most
  # MAX_FILE_READS in all. Where a path can't be followed, it records the
  # case (ImportWalk's SUBMODULE and NOT_UTF_8).
  class ImportTree
    MAX_FILE_READS = 100
    # As a file system gives up on a chain of links (ELOOP).
    MAX_LINKS = 40
    SUBMODULE = 'submodule'
    NOT_UTF_8 = 'not_utf_8'
    BASE64 = 'base64'

    # Raised once the tree has read MAX_FILE_READS files and needs another.
    class ReadsExhausted < StandardError; end

    attr_reader :gaps

    # +entries+ are the recursive tree's (SkillSupport::TreeEntry), of
    # +repository+ on +github+'s host; +targets+ the ImportTargets a link's
    # target resolves through.
    def initialize(github, repository, entries, targets:)
      @github = github
      @repository = repository
      @entries = entries.group_by { |entry| ProtectedPaths.key(entry['path']) }
      @targets = targets
      @protected = {}
      @gaps = []
      @texts = {}
      @reads = 0
    end

    # Every path protected so far, each once.
    def protected_paths
      @protected.values
    end

    # Records a case the walk can't follow, with the path it stopped at
    # where there is one, and gives nothing to follow.
    def gap(case_name, path = nil)
      gap = { case: case_name, path: path }.compact
      @gaps << gap unless @gaps.include?(gap)
      []
    end

    # The files +path+ names, protecting it, and each link on the way with
    # its target. A path the base lacks names none and isn't followed, so
    # a pull request that adds it is held; a directory protects its path
    # and goes no further.
    def files(path, links = 0)
      protect(path)
      reach(path.split('/'), 0, links)
    end

    # +entry+'s text, or nil when it isn't UTF-8.
    def text(entry)
      sha = entry['sha']
      unless sha.is_a?(String) && SkillSupport::GitTree::OBJECT_ID.match?(sha)
        raise SkillSupport::UnexpectedResponse, "a tree of #{@repository} lists a file without a valid object id"
      end

      @texts[sha] = read(sha) unless @texts.key?(sha)
      @texts[sha] || gap(NOT_UTF_8, entry['path']).first
    end

    private

    def protect(path)
      @protected[ProtectedPaths.key(path)] ||= path
    end

    # The files reached from the entries at the first +index+ + 1 of
    # +segments+.
    def reach(segments, index, links)
      @entries.fetch(ProtectedPaths.key(segments.first(index + 1).join('/')), []).flat_map do |entry|
        reached(entry, segments, index, links)
      end
    end

    def reached(entry, segments, index, links)
      last = index == segments.length - 1
      return gap(SUBMODULE, entry['path']) if SkillSupport::TreeEntry.submodule?(entry)
      return through_link(entry, segments.drop(index + 1), links) if SkillSupport::TreeEntry.link?(entry)
      return (last ? [] : reach(segments, index + 1, links)) if SkillSupport::TreeEntry.directory?(entry)

      last && SkillSupport::TreeEntry.file?(entry) ? [entry] : []
    end

    def through_link(link, rest, links)
      protect(link['path'])
      return [] if links >= MAX_LINKS

      target = text(link)
      return [] unless target

      @targets.link(link['path'], target).flat_map { |resolved| files([resolved, *rest].join('/'), links + 1) }
    end

    def read(sha)
      raise ReadsExhausted if @reads >= MAX_FILE_READS

      @reads += 1
      blob = @github.api("repos/#{@repository}/git/blobs/#{sha}")
      unless blob.is_a?(Hash) && blob['encoding'] == BASE64 && blob['content'].is_a?(String)
        raise SkillSupport::UnexpectedResponse, "a blob of #{@repository} came back without its content"
      end

      text = blob['content'].unpack1('m').force_encoding(Encoding::UTF_8)
      text if text.valid_encoding?
    end
  end
end
