# frozen_string_literal: true

require_relative 'protected_paths'

module CopilotCheck
  # A recursive tree's entries (SkillSupport::TreeEntry) looked up as a
  # file system may open their paths (ProtectedPaths.key), so that every
  # entry a path may name is found, each key computed once.
  class TreeIndex
    SEPARATOR = '/'

    def initialize(entries)
      @keyed = entries.map { |entry| [ProtectedPaths.key(entry['path']), entry] }
      @entries = @keyed.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end

    # The entries at +segments+, a path's first segments.
    def at(segments)
      @entries.fetch(ProtectedPaths.key(segments.join(SEPARATOR)), [])
    end

    # The entries below the directory at +path+.
    def below(path)
      prefix = ProtectedPaths.key(path)
      @keyed.filter_map do |key, entry|
        entry if key.length > prefix.length && key.first(prefix.length) == prefix
      end
    end

    # Whether +path+ may name something: it does, or a link or submodule
    # on its way may lead anywhere.
    def present?(path)
      segments = path.split(SEPARATOR)
      segments.each_index.any? do |index|
        at(segments.first(index + 1)).any? do |entry|
          index == segments.length - 1 || SkillSupport::TreeEntry.link?(entry) ||
            SkillSupport::TreeEntry.submodule?(entry)
        end
      end
    end
  end
end
