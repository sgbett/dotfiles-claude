# frozen_string_literal: true

# Keeps documents that restate each other in step at commit time
# (sgbett/dotfiles-claude#53): scripts/hooks/pre-commit runs it, and SETUP.md
# gives the markers, the install and the limits.
require_relative 'in_step/markers'
require_relative 'in_step/hunks'
require_relative 'in_step/staged_changes'
require_relative 'in_step/check'
require_relative 'in_step/report'
require_relative 'in_step/hook'
