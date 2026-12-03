<!-- profiles/work-organisation.md — portable issue, PR and document practice -->

# Work organisation

How work is organised on GitHub so the issue tracker makes sense at a glance, and how documents that restate each other are kept in step — safe to adopt standalone. Imported by a global or project `CLAUDE.md`. No dependency on private skills or paths.

- **One ticket per area.** Related problems in one area go in one issue with a checklist of line items — "three minor import fixes" is one issue with three items, not three issues that reference each other. Before filing, look for an open issue covering the area and add to it.
- **Sub-issues only for big items.** An item gets its own sub-issue only when it's big enough to need its own breakdown. GitHub's sub-issue link is the only hierarchy — never write `Parent: #N` or "Part of #N" into a body.
- **A parent doesn't close before its sub-issues.** While one is open the parent stays open, so nothing is left dangling. A parent that must close first has each open sub-issue resolved, deferred into a new or existing issue that tracks its work (a comment saying it's deferred isn't tracking), or unlinked to stand on its own: the owner decides which.
- **"Blocked by" is a strict dependency.** Link an issue as blocked by another only when delivering it before the blocker resolves would give a wrong, wasted or substantially reworked result. Automation that delivers issues stops on any open blocker until it closes or the link is removed. A blocked issue can still gain detail, plans and links in the meantime. Loose ordering ("easier after", priority, a shared area, a merge-conflict risk) goes in the body as `Refs #N`, never as a link. An issue that waits on another isn't part of it, so it's never also that issue's sub-issue: a child blocked by its parent deadlocks once the parent waits on its children. A wait on a date or an outside event (a soak period, a client's reply) gets a gate issue, `[Gate] <condition>`, that holds nothing but the link and closes when the condition is met, because automation doesn't read "not before" in a title. A dated step inside a larger issue moves out into its own issue, so the gate holds only that step.
- **Edit issues in place.** Correct an issue by editing it; never close and recreate one that's in flight — someone may already be working against it, and a replacement breaks references. A new issue is for genuinely new work.
- **Fix inline over filing follow-ups.** Fix a defect found during a PR — raised by a trusted reviewer, flagged by the repository's review bot and confirmed when checked, or a cheap pre-existing one in code the PR touches — in that PR. A trusted reviewer is, by GitHub's record rather than their own say-so, the repository's owner, a member of the organisation that owns it (even one without access to it), an invited collaborator at any permission level, or the GitHub account you're working as; nobody else is, the review bot included. File a follow-up only when the fix is substantial (new design, cross-cutting change, large scope).
- **Out-of-scope fixes are recorded, not silent.** Changes stay within the stated objective; an opportunistic fix beyond it becomes a line item on the issue, so the widened scope is visible in the record.

## Documents that restate each other

When one document restates another and one side changes, the other goes stale.

- **Which side wins.** The live rule wins over a dated record (a delivered plan, a review, an accepted ADR, a closed issue), and a source over its copy (a vendored file, an index line, an example). Open issues and live documents aren't records: they're still edited in place.
- **Supersede a dated record, don't rewrite it.** A record that a later decision overtakes is marked "Superseded by" with a link to what replaced it, and otherwise left as written; a clarifying edit is fine.
- **When a rule changes, fix its restatements in the same change.** Within the repository, each live restatement is corrected or replaced by a link, and a dated record is superseded as above; copies in other repositories follow. Link rather than restate where a link serves the reader.
- **A conflict met mid-task is named, not settled silently.** Act on the side that wins, name both, and fix the other, as an out-of-scope fix where it lies beyond the task. Where neither is clearly the source or the live one, ask rather than pick.

## HLR (High-Level Requirement) issues

An HLR is a GitHub issue that captures the *why* before implementation: the problem and the outcome. Create one for work that needs explicit acceptance criteria, a feature whose problem and solution need articulating, or work likely to spawn several tasks.

A plain HLR knows *what* it wants and leaves *how* open. It captures:
- **Problem:** what's wrong, missing or needed
- **Approach:** high-level direction, not implementation detail
- **Acceptance criteria:** how we'll know it's done (where inferrable)
- **Context:** related issues, discussions, background

Label `project:hlr`; title prefix `[HLR] ` (e.g. `[HLR] Implement incremental analysis capability`).

**A discovery HLR** doesn't yet know *what*. That is worked out with whoever decides (the repository's owner, or someone they name) before any build, and the answers are theirs. Label it `discovery` too, creating the label in a repository on first use; a plain HLR stays unmarked.

Its body needs no headings, checkboxes or acceptance criteria. It makes clear why it matters and what isn't known, the questions (grouped as the subject suggests), what would resolve it as far as known, and anything parked behind it. It holds questions, not answers: an existing approach is linked or parked, not laid out for choosing; an ADR already covering the area is linked and developed, not restarted, and the two kept consistent.

**It is resolved, not delivered,** by a written result in whatever shape fits: requirements, a model or vocabulary, a choice between options, an ADR, a plan, a policy, a reasoned "no". Usually a PR commits it and closes the issue. A result that fits in an issue goes in a follow-up issue, or in place: it is added below the discovery text with new acceptance criteria, any outcome boxes are ticked, and only then does the label come off. Before it closes, the result is written somewhere durable and linked from the issue, and nothing parked behind it still states what the discovery overturned.

**What waits on it** is blocked by it (the strict dependency above), never its sub-issue. Resolving in place closes nothing: revise each waiting issue and remove a link that no longer holds.

**Sub-issues don't inherit closure.** GitHub's sub-issue link (GraphQL `addSubIssue`) doesn't propagate closing, so the PR needs its own `Closes #N` for each sub-issue as well as the parent, written `Closes owner/repo#N` for an issue outside the PR's base repository. Closing keywords in a PR's description act only when the PR targets the default branch: into any other branch (a release or project branch), close the issues by hand.
