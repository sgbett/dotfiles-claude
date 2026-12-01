# frozen_string_literal: true

require_relative 'instruction_files'

module SkillSupport
  # The instruction files (InstructionFiles) a repository holds at one
  # commit, which is what Claude Code reads there as its rules. Read through
  # GitHub rather than the checkout, so the change under review can't alter
  # the rules it is judged by. Only a 404 means a file is absent; any other
  # failure raises.
  class RulesSources
    # A symlink to a file reads as that file; RepositoryFiles refuses any other.
    FILE = 'file'
    SYMLINK = 'symlink'
    SUBMODULE = 'submodule'
    DOWNLOAD_URL = 'download_url'
    FILE_TYPES = [FILE, SYMLINK].freeze
    CONTROL_CHARACTER = /[[:cntrl:]]/

    Document = Struct.new(:path, :text)

    # +files+ is the RepositoryFiles to read through, which fixes the host.
    def initialize(files)
      @files = files
    end

    # A Document for each source +repository+ has at +ref+, a commit: the
    # project memory, else the AGENTS.md fallback, then the rules in path
    # order.
    def read(repository, ref)
      memory = present(repository, InstructionFiles::PROJECT_MEMORY, ref)
      memory = present(repository, InstructionFiles::AGENTS_FALLBACK, ref) if agents_fallback?(repository, memory, ref)
      memory + rules(repository, InstructionFiles::RULES_DIRECTORY, ref)
    end

    private

    def present(repository, paths, ref)
      paths.filter_map do |path|
        text = file(repository, path, ref)
        Document.new(path, text) if text
      end
    end

    # CLAUDE.local.md is read only to see that it's there: it is a person's
    # own, normally ignored, so it is no source of a repository's rules.
    def agents_fallback?(repository, memory, ref)
      unread = InstructionFiles::AGENTS_FALLBACK_UNLESS - InstructionFiles::PROJECT_MEMORY
      memory.empty? && unread.none? { |path| file(repository, path, ref) }
    end

    def file(repository, path, ref)
      content = @files.read(repository, path, ref: ref)
      raise UnexpectedResponse, "#{path} is a directory, not a file" if content.is_a?(Array)

      content
    end

    def rules(repository, directory, ref)
      listing = @files.read(repository, directory, ref: ref)
      return [] if listing.nil?
      raise UnexpectedResponse, "#{directory} is a file, not a directory" unless listing.is_a?(Array)

      listing.map { |entry| [checked_path(directory, entry), type(entry)] }.sort.flat_map do |path, type|
        listed(repository, path, type, ref)
      end
    end

    # The contents API lists a submodule in a directory as a file without a
    # download_url.
    def type(entry)
      submodule = entry['type'] == FILE && entry.key?(DOWNLOAD_URL) && entry[DOWNLOAD_URL].nil?
      submodule ? SUBMODULE : entry['type']
    end

    # A symlink is read whatever its name, as Claude Code follows one to a
    # directory of rules, which the contents API can't read as a file.
    def listed(repository, path, type, ref)
      return rules(repository, path, ref) if type == 'dir'
      raise UnexpectedResponse, "#{path} is a #{type}, not a file or directory" unless FILE_TYPES.include?(type)
      return [] unless InstructionFiles.rule?(path) || type == SYMLINK

      text = file(repository, path, ref)
      InstructionFiles.rule?(path) && text ? [Document.new(path, text)] : []
    end

    # A path the listing gives must be an entry of the directory listed.
    def checked_path(directory, entry)
      path = entry['path'] if entry.is_a?(Hash)
      unless path.is_a?(String) && path.start_with?("#{directory}/") && !CONTROL_CHARACTER.match?(path)
        raise UnexpectedResponse, "the listing of #{directory} names an entry outside it"
      end

      path
    end
  end
end
