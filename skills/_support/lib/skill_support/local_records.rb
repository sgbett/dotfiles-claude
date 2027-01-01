# frozen_string_literal: true

require_relative 'private_file'

module SkillSupport
  # Where a skill keeps what only this checkout holds about one thing it
  # works on, one file to a purpose: <git common dir>/<directory>/<key><suffix>,
  # in the git directory every worktree shares, where no commit or push can
  # carry it.
  class LocalRecords
    # What a skill's identifiers use. An empty key would put every record in
    # one file, and a slash could lead through a symlink out of the directory.
    KEY = /\A[A-Za-z0-9_=-]+\z/

    # +directory+ is the skill's own there, so that no skill's files sit
    # under another's name. +key+ names the thing.
    def initialize(common_directory, directory:, key:)
      raise UnsafePrivatePath, "#{key.inspect} can't name a file" unless KEY.match?(key)

      @common_directory = common_directory
      @directory = directory
      @key = key
    end

    # The path of the file ending in +suffix+, in the skill's directory under
    # the git directory's real path.
    def path(suffix)
      File.join(File.realpath(@common_directory), @directory, "#{@key}#{suffix}")
    end
  end
end
