# frozen_string_literal: true

module Do
  # A file /do keeps locally for each issue, one to a purpose:
  # <git common dir>/do/<issue node id><suffix> (SkillSupport::LocalRecords).
  class IssueFile
    DIRECTORY = 'do'

    def initialize(suffix)
      @suffix = suffix
    end

    # Where the file of the issue with GraphQL node id +node_id+ lives.
    def path(common_directory, node_id)
      key = SkillSupport::Identifiers.node_id!(node_id)
      SkillSupport::LocalRecords.new(common_directory, directory: DIRECTORY, key: key).path(@suffix)
    end

    GATE = new(SkillSupport::GateFile::SUFFIX)
    LOCK = new(SkillSupport::RecordLock::SUFFIX)
  end
end
