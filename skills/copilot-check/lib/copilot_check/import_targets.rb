# frozen_string_literal: true

require_relative 'local_roots'

module CopilotCheck
  # The repository paths an import, or a symlink's target, names. A
  # relative one resolves from the directory of the file that holds it, its
  # .. segments as written; an absolute one, or an import from the home
  # directory (@~/...), names a repository path only under one of the
  # LocalRoots. Anything outside the repository names none, as no pull
  # request changes it.
  class ImportTargets
    HOME_PREFIX = '~/'
    SEPARATOR = '/'
    CURRENT = '.'
    PARENT = '..'

    # +roots+ is the LocalRoots; +home+ the home directory, nil when the
    # environment gives none.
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
      return from_home(raw) if raw.start_with?(HOME_PREFIX)

      target(from, raw)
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
      segments, escaped = normal(relative)
      return @roots.outside(relative) if escaped
      return [] if segments.empty?

      [segments.join(SEPARATOR)]
    end

    # +path+'s segments with empty and . ones dropped and each .. taking the
    # one before it, and whether a .. went above the root.
    def normal(path)
      escaped = false
      segments = path.split(SEPARATOR).each_with_object([]) do |segment, kept|
        next if segment.empty? || segment == CURRENT

        if segment != PARENT
          kept.push(segment)
        elsif kept.pop.nil?
          escaped = true
        end
      end
      [segments, escaped]
    end
  end
end
