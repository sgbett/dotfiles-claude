# frozen_string_literal: true

module Do
  module Reasons
    # The message of each reason only record gives, keyed by the reason.
    RECORD_MESSAGES = {
      no_ledger: "None of the issue's first 100 comments is a ledger: none by a trusted author begins with " \
                 '<!-- do:breakdown -->. Nothing was written.',
      box_missing: 'Each box the call names must match exactly one box as GitHub renders it, at any depth in ' \
                   'the issue body and at the top level in the ledger, and those under missing match none or ' \
                   'several (sub-issue also needs a plain item, with no box for the sub-issue yet). Nothing was ' \
                   'written.',
      body_changed: "The issue body's boxes are no longer those preflight facts counted, whose boxes digest the " \
                    'call was given, or the body changed between this call reading it and writing it: someone ' \
                    'else has edited it. Nothing was written; /do can resume once they have finished.',
      untrusted_issue_author: "The issue's author isn't trusted, so record never edits its body. Nothing was " \
                              'written.',
      not_a_sub_issue: "That number isn't one of this issue's sub-issues in this repository, as GitHub lists " \
                       'them. Nothing was written.',
      untrusted_sub_issue: "That sub-issue's author isn't trusted, so its title never goes in the ledger. " \
                           'Nothing was written.',
      no_such_finding: 'The gate file has no finding with that G<k>. Nothing was written.',
      gate_answered: 'The gate file already holds a different answer from the owner for that finding, which ' \
                     'only the owner changes. Nothing was written.',
      gate_unanswered: 'This repository is public, and the gate file holds no answer from the owner for that ' \
                       'finding. Ask the user whether to fix it here or stop so the owner can use a private ' \
                       'security advisory, saying whether the flaw predates the branch; record the answer with ' \
                       'gate answer, then run gate publish again.',
      gate_line_missing: 'The ledger has no Gate line for that finding, so marking it would leave no record of ' \
                         'it there. Nothing was written.',
      ambiguous_checkbox: 'Lines of the issue body or the ledger (target; lines, counting from 1) read like ' \
                          'checklist boxes that /do cannot place as GitHub renders them: a box with no list ' \
                          'marker, with a tab, odd spacing or nothing after it, behind an escape, a character ' \
                          'reference or a non-ASCII space, inside HTML or a footnote, where GitHub may not start ' \
                          'a list or may make a heading or a table, a carriage return GitHub reads as a line ' \
                          'break, or a form feed or vertical tab. Nothing was written. Tell the user, who can fix ' \
                          'those lines and run /do again.'
    }.freeze
  end
end
