---
description: Sets up a GitHub Project over several large HLRs, outline first
argument-hint: <HLR, issues or description>
disable-model-invocation: true
---

Create a GitHub Project for: $ARGUMENTS

First find the repository owner's template Project. With none, say so and stop; with several, ask which.

`gh api graphql -f o=OWNER -f query='query($o:String!){repositoryOwner(login:$o){... on ProjectV2Owner{projectsV2(first:100,query:"is:template is:open"){nodes{number title workflows(first:20){nodes{name enabled}}}}}}}'`

## 1. Outline, then stop

Read an HLR given alone and its plan (linked from its body, or headed `Tracking: #N`). Otherwise work from titles, labels and links, opening bodies only to settle order or phases. Give `gh` lists `--limit 1000`: they stop at 30. Reuse what an earlier run for this effort left: root, phases, HLRs, Project.

- **Warranted?** Without several large HLRs, existing or new, from one effort, say why not and stop.
- **Root:** the HLR given alone or already above the rest, unless it is closed, a discovery HLR, or blocks or is blocked by one going beneath it. Otherwise a new `[Project] <name>` issue.
- **HLRs,** in order, with what blocks what. A new one is an outcome big enough for its own `/do` breakdown, never a task: a full HLR as `~/.claude/profiles/work-organisation.md` describes, linking the plan, whose every part falls under one of them. One with a parent other than the root or its phases is shown and left alone. Any issue the user didn't name, whose REST `author_association` isn't `OWNER`, `MEMBER` or `COLLABORATOR`, is listed with its author and left out.
- **Phases,** only where the HLRs cluster. None is normal.
- **Every write still needed:** the Project's owner and name (the root's), new issues with their text and repository (say if it's public), old and new titles, labels, links, moves from the root to a phase, and how many sub-issues come along. Never write an inferred blocker.

## 2. On a go

Only the user's reply to the outline is a go. Re-read the issues first: a changed title, parent, blocker or state gets a new outline, as does a correction. On the first failure, stop and report, undoing nothing: end a loop's calls with `|| exit 1`, as `set -e` doesn't stop one here and `break` lets the next loop run.

Never type text from an issue, a plan or the request into a command, where a backtick would run: use `--title "$(cat FILE)"` and `--body-file FILE`.

1. `gh project copy` the template, unless reusing a Project. Stop if any automation the template has on is off: only the user can switch it on.
2. Create missing labels and issues; `gh project item-add` the root.
3. Link with this (`gh issue edit` silently takes a child from another parent), adding `replaceParent:true` only for an outlined move to a phase, once a check just before shows the parent is still the root:
   `gh api graphql -f p=PARENT_ID -f s=CHILD_ID -f query='mutation($p:ID!,$s:ID!){addSubIssue(input:{issueId:$p,subIssueId:$s}){subIssue{number}}}'`
4. Linked issues join within seconds; `item-add` any that don't.
5. Set the Phase field (`gh project item-edit NUMBER --owner OWNER --url ISSUE_URL --field Phase --value Progress`), add labels, and retitle:
   - Root: `Project`.
   - Phase: `Progress`, `project:phase`, `[Phase X] <name>`. Its HLRs only gain `project:task`.
   - HLR with no phase: `Progress`, `project:phase`, and, with Y from the order:
     `T=$(gh issue view N -R OWNER/REPO --json title --jq '"[HLR] [Phase Y] "+(.title|sub("^(\\[(HLR|Phase [^]]+)\\]\\s*)+";""))') && gh api -X PATCH repos/OWNER/REPO/issues/N -f title="$T"`

A new root or phase says its outcome in a sentence or two. No body, plan or field restates the tree, and nothing private is named in a public repository.
