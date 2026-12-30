# Workflow Guide

How work moves from idea to merged change.

## The flow

1. **HLR issue** frames the *why* — problem, outcome, acceptance criteria; a discovery HLR, where what to do is still open, frames its questions instead (see `~/.claude/profiles/work-organisation.md`).
2. **A discovery HLR is worked out with the owner first.** `/do` stops on one, on any issue below one, however many levels down, and on any issue with an open "blocked by" link. Run on a parent, it leaves unbuilt a sub-issue that is itself a discovery HLR or blocked, and keeps the parent open: run it on the parent again once the wait is over. Resolved in place, it loses the `discovery` label only once its body states the result and its acceptance criteria.
3. **A plan, only when warranted.** `/do`'s breakdown comment is the default design record. A separate plan is for work spanning several workstreams, or with research to keep. If one exists, the **HLR references it** (link the plan path from the issue) and the plan's header names the issue (e.g. `Tracking: #N`).
4. **`/do <issue>` takes over.** It follows the project's own conventions, decides full path vs lean off-ramp, and breaks the work into line items — a sub-issue only for an item big enough to need its own breakdown. It builds, QAs, runs the security gate when warranted, and opens the PR. Running it approves the issue as written. Past the stops in step 2, it asks before overriding anything the issue says, and it builds a call the issue left open and puts it to you on a draft PR: the rule is "Whose call" in `skills/do/SKILL.md`.

Small issues take `/do`'s lean path (no specialist panel, QA inline); the ledger, security gate and PR still apply. A trivial change with no issue behind it lands as the repository's git tier says (`~/.claude/profiles/git-workflow.md`).

There is no GitHub Project by default: an HLR, a plan where warranted and `/do` cover ordinary work. When several large HLRs fall out of one effort, `/project:create` sets one up over them.

## Where plans live

| Location | When | Naming |
|----------|------|--------|
| `~/.claude/plans/` | scratch / not yet tied to an issue | auto or kebab-case |
| `<project>/.claude/plans/` | linked to a GitHub issue | date-prefixed, e.g. `20260215-thing.md` |
| `~/.claude/playbooks/` | a distilled, reusable procedure | descriptive kebab-case |

In the dotfiles repo itself, `plans/` is gitignored scratch; tracked docs go in `docs/`.

## Promoting a plan to a playbook

When a completed plan proves stable and reusable, distil it to actionable steps in `~/.claude/playbooks/<name>.md`, leaving out the research and rationale, and link the playbook back to the plan. The original stays where it is: plans are project artefacts and part of the record.
