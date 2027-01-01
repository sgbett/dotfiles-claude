# frozen_string_literal: true

require_relative 'private_file'

module SkillSupport
  # Where a skill keeps what only this checkout holds about one thing it
  # works on, one file to a purpose: <git common dir>/<directory>/<key><suffix>,
  # in the git directory every worktree shares, where no commit or push can
  # carry it.
  class LocalRecords
    # +directory+ is the skill's own there, so that no skill's files sit
    # under another's name. +key+ names the thing, and is an identifier the
    # caller has already validated.
    def initialize(common_directory, directory:, key:)
      @common_directory = common_directory
      @directory = directory
      @key = key
    end

    # The path of the file ending in +suffix+, in the skill's directory under
    # the git directory's real path.
    def path(suffix)
      directory = File.join(File.realpath(@common_directory), @directory)
      path = File.join(directory, "#{@key}#{suffix}")
      return path if File.dirname(File.expand_path(path)) == directory

      raise UnsafePrivatePath, "#{path} is outside #{directory}"
    end
  end
end
