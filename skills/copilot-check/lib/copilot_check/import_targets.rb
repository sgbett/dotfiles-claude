# frozen_string_literal: true

require_relative 'local_roots'

module CopilotCheck
  # The repository paths an import, or a symlink's target, names. A
  # relative one resolves from the directory of the file that holds it, its
  # .. segments as written; an absolute one, or an import from the home
  # directory (@~/...), names a repository path only under one of the
  # LocalRoots. Anything outside the repository names none, as no pull
  # request changes it. A link may lead to the repository's root, '', as
  # "shared -> ." does; an import of the root names nothing to read.
  class ImportTargets
    HOME_PREFIX = '~/'
    SEPARATOR = '/'

    # +roots+ is the LocalRoots; +home+ the home directory, nil when the
    # environment gives none.
    attr_reader :roots

    def initialize(roots, home:)
      @roots = roots
      @home = home
    end

    # Whether an import from the home directory (@~/...) can be resolved.
    def home?
      !@home.nil?
    end

    # Those of an import of +raw+ in the file at +from+, a repository path.
    def import(from, raw)
      (raw.start_with?(HOME_PREFIX) ? from_home(raw) : target(from, raw)).reject(&:empty?)
    end

    # Those of a symlink at +from+ to +raw+, where no ~ is expanded.
    def link(from, raw)
      target(from, raw)
    end

    private

    def from_home(raw)
      return [] if @home.nil?

      @roots.repository_paths(File.join(@home, raw.delete_prefix(HOME_PREFIX)))
    end

    def target(from, raw)
      return @roots.repository_paths(raw) if raw.start_with?(SEPARATOR)

      relative = File.join(File.dirname(from), raw)
      segments, escaped = LocalRoots.segments(relative)
      escaped ? @roots.outside(relative) : [segments.join(SEPARATOR)]
    end
  end
end
