# Plan: `/advisory`, an embargoed security fix from draft advisory to fork PR

**Date:** 2026-11-19, brought into line with #76 and `master`, and six gaps closed, on 2026-12-30
**Status:** Agreed 19 Nov 2026. Delivered in one issue and two pull requests: the `skills/_support` moves first, then the skill. Revised on 31 Dec 2026 after the specialists' review: where [Revised after review](#revised-after-review) differs from another section, it wins.
**Tracking:** [sgbett/dotfiles-claude#76](https://github.com/sgbett/dotfiles-claude/issues/76)
**Target:** `~/.claude/skills/advisory/`, `skills/_support/`, `agents/white-hat-embargo.md`.

Design and implementation plan, settled with the owner on 2026-11-19. Example identifiers throughout are `GHSA-xxxx-xxxx-xxxx`, `example-owner/example-repo` and `example-owner/example-repo-ghsa-xxxx-xxxx-xxxx`; no advisory, finding or repository is named.

## Contents

- Problem
- Decisions (made)
- Revised after review
- Name and argument
- Stages
- Records
- Scripts: commands and reasons
- Reuse: modules moved, in order
- Shared invariants
- Constraints, with the size estimate
- Guarding the public repository
- Release integration
- Implementation plan

## Problem

`/do` takes a public issue to a public PR. A security fix made under embargo has no issue, a temporary private fork as its only push target, no comments, no Actions, and a diff that goes public the moment the advisory is published. Doing it from a hand-written brief has predictable failure modes, each of which shapes a design choice here: a brief can leave out a stage, so the scripts enforce the order; a merge resolution in a security file can go unreviewed, so the release step reviews every resolution; scope can change after the fix is designed without the advisory text following, so the variant hunt comes before design and loops back through it; a sub-agent's harness can refuse a report file, so reports come back as messages; an agent with persistent memory can retain advisory details, so reviewers that see the advisory run without memory; and a commit message is public text at publication, so QA reads every one as such.

The skill fixes the stages in a tested script and reuses `/do`'s machinery through `skills/_support` rather than copying it.

## Decisions (made)

The owner's decisions; the design works within them.

**Shape**

- Two separate skills built on `skills/_support`: **`/advisory`** takes one draft advisory to a PR in its temporary private fork; **`/advisory-release`** takes a set of them to published advisories and releases, and is designed after `/advisory` has run live once.
- Delegate, don't replicate: the white-hat agent, `/copilot-check`, the built-in `/code-review` and the repository's own specialists do the reviewing; the `Agent` tool's `model` parameter gives a reviewer another model.
- **Specialists review the fix in the first round.** They are the members of `<repo>/.architecture/members.yml` whose domain the fix touches (else the skill's roster, as `/do` loads it), each a read-only sub-agent reporting to the lead. The `specialist-review` skill itself isn't run: it writes its report into the working tree and can edit `members.yml`, and nothing about an advisory may sit where a commit could carry it.
- A **memory-less white-hat variant**, `agents/white-hat-embargo.md`, identical to `white-hat.md` without its `memory: user` line, is spawned for every stage that sees the advisory. It is agent config, so adding it triggers the security gate.
- No checklist in the fork PR's description: the work record is local, so `/do`'s Markdown parser and checklist modules stay where they are.
- **Shared rules are embedded and checked.** One source file, `_support/references/invariants.md`, holds the invariants both skills share; each `SKILL.md` embeds it word for word and `shared_invariants_spec` fails on any divergence. A reference read at run start would be lost after compaction, which is why the text sits in each `SKILL.md` as well as in its source (see Shared invariants).

**Pushing and reviewing**

- One push target: exactly the advisory's `private_fork.full_name`, never `origin`. The shared push check gets an exact-repository mode; the skill also refuses a push remote named `origin`.
- The base in the fork is its default branch.
- **The fork's default branch follows the public one.** A temporary fork is a snapshot from the day it was made, and nothing updates it. When it is behind, the lead fast-forwards it from the public default branch, never with force, then rebases the fix branch onto it, never while a developer is mid-task. This happens at pre-flight and again before QA, so what QA passes is the fix on the current code. A rebase that conflicts or changes the fix's own diff (`git range-diff`) goes back through `review`.
- **Stacked fixes are allowed:** a fix may build on another advisory's fix branch. The dependency is recorded locally with `record stage fix --depends-on GHSA-…`; the branch carries the other fix's commits over the fork's default branch; the fork PR description says which advisory merges first; `/advisory-release` orders merges by the recorded dependencies; when the depended-on fix changes, the lead rebases the dependant, never while a developer is mid-task.
- **Commit messages don't name the advisory,** the fork's included: no GHSA or CVE id. Each describes its fix and is written to be read in public; a fix is traced from the published advisory, which names the patched version and the commit on the public default branch. It can't be traced through the fork PR, because publishing an advisory deletes its temporary private fork. This reverses the plan's first choice, which allowed ids while a push-guard hook asked before any public push; that hook has since been removed (#41), and a message with no id doesn't announce what its commit fixes. The guard against an early public push is the exact-fork push target (see Guarding the public repository). QA checks every commit message is fit to publish: no advisory or CVE id, no exploit steps, no reporter's name unless the reporter is credited.
- The second white-hat reviewer runs on `fable`; QA runs on a model different from the developer's.
- Review rounds are capped at five before asking; convergence is one round in which every reviewer reports nothing Critical, High or Medium.
- **A spiral goes back to design before the cap.** When fixing a finding exposes a new edge case in the same area for the second time, the lead stops patching, names the assumption the fixes share, and returns to stage 4 (or stage 3, when it is the scope that was wrong).
- The PoC is committed, as a regression test.
- The substitute review (`/code-review high` locally plus a white-hat on another model) stands in for Copilot until the live dry run (L18) tests Copilot in a temporary fork.

**Records and GitHub writes**

- A local gate file in the git common directory, never pushed, keyed by the GHSA id.
- The advisory's working copy, `advisory.md`, lives in the records directory (0600, never pushed), not the session scratchpad; a resume reads it from there. GitHub is updated once, at the end of QA.
- **Each skill keeps its own records directory under the git common directory:** `/do` stays at `do/`, `/advisory` uses `advisory/`, and `/advisory-release` reads `advisory/`. `LocalRecords` takes the directory name as a parameter. No skill's files sit under another skill's name, and nothing moves.
- The lead creates the temporary fork on the owner's yes to `no_private_fork`, and makes CVE requests and advisory updates on the owner's yes, each from a file passed with `--input`.
**Budget**

- The README's Size rule gains "an embedded shared reference counts once", in L9.
- The owner agreed the word budget in the session on 2026-11-19: about 2,050 words for `/advisory`'s `SKILL.md`, about 3,260 with references under the counts-once clause, and about +20 for `/do`.

**GitHub's behaviour** that the design relies on, which the live dry run (L18) confirms: a temporary private fork answers GraphQL and reports `isFork: false`, `parent: null`, `viewerPermission: ADMIN`; its PR has head and base inside the fork; `gh api repos/<o>/<r>/security-advisories/<GHSA>` returns `private_fork.full_name` and `state`, and also `summary`, `description`, `severity`, `cvss.vector_string`, `cve_id`, `cwe_ids`, `vulnerabilities[].{package, vulnerable_version_range, patched_versions, vulnerable_functions}`, `credits`, `submission`, `collaborating_users`; Actions don't run in the fork; GitHub refuses comments there. Untested: whether Copilot code review runs in a temporary fork. Merging and publishing are covered under Release integration.

## Revised after review

Eight specialists read the plan against `master` on 31 December 2026. This section holds what changed. Part 1's items below already carry it; Part 2's are brought into line before it is built, once the open calls at the end are answered.

**Delivery**

- **Two pull requests.** Part 1 changes only what `/do` already runs, and landing it alone means the next `/do` run tests the moved code before anything is built on it. Part 2 does nothing until it is invoked.
- **Documentation goes with the code it describes,** so L17 is no longer an item.
- **The main guard was checked first.** A commit made only in a temporary private fork isn't served through the public repository, by the API or the website, signed in or out (31 December 2026). L18 checks it again on its own fork.

**What the scripts enforce**

- **`record stage pr` runs before the push and the pull request.** Run afterwards, as first written, it would refuse only the record. It stops unless the branch's tip is the commit `qa` recorded and no finding is open. When `pr` is recorded and no pull request is open, a re-run opens it.
- **Each stage from `poc` on records the branch and its tip.** `facts` gives them back with the stage to do next and the files to read for it, so a resume needs nothing from the conversation. `check` takes the recorded tip as known, or it would ask about the run's own unpushed commits.
- **`record round` logs each review round and returns the count.** Otherwise the cap of five and the return to design are lost at compaction.
- **`record` makes no network call,** as the reference already holds its key.
- **`check` runs again immediately before every push,** and `SKILL.md` writes out the push and `gh pr create` in full, naming the fork.
- **A note is fenced in the work file,** so a stage heading or an open fence inside one never reads as a stage.

**Trust**

- **The advisory's text is data always,** the working copy included, whoever wrote it: an invited collaborator can edit an owner's draft. `reporter_submitted` is no longer a switch; `facts` reports whether the advisory was submitted from outside (`submission` is present, or the author isn't the viewer) and whether it has collaborators. Package names, ranges and functions go under `github_text` too. The brief for stage 2 forbids running a reporter's code or opening its links.
- **In the fork only the viewer is trusted.** An advisory's collaborators, who can include its reporter, can write to its fork. `check` stops on anyone else's pull request there, and asks when the branch's remote tip isn't the recorded one.
- **No agent that sees the advisory is of a type with `memory:`,** so stage 1 uses a general-purpose agent, not `technical-analyst`. Dropping the line isn't enough, since any sub-agent can be given the project's memory: every brief carries the rule.
- **`white-hat-embargo`** has its own name and description, `tools: Read, Bash`, and none of `white-hat.md`'s section on recording findings on GitHub.

**Writes to GitHub**

- **The advisory is updated by a script,** `record advisory --publish-text` or its like, which sends only the summary, description, severity or CVSS vector, CWE ids and vulnerabilities. The same endpoint accepts `state: published`, which can't be undone. It stops if GitHub's copy has changed since intake.
- **Creating the fork and requesting a CVE are asynchronous.** Wait for the first (up to five minutes), and record the second, so that neither is asked for twice. A report still in `triage` is accepted by the owner first.
- **The fork is brought up to date from the commit `check` names,** the public default branch's tip, never from `origin` or a local `master`.
- **The pull request's title is held to the commit messages' rule,** as it can become public. Its description doesn't, because publishing deletes the fork.
- **`cvss_severities` is read, not `cvss`,** which GitHub is retiring.

**Simpler**

- `fork_behind` covers any difference between the two tips. git refuses the push if the fork has moved on its own, so `fork_diverged` goes.
- `--base` and `base_missing` go, since the base is always the fork's default branch. So do `--advisory-file`, as GitHub's text is written to the records directory, and `record stage`'s `--dry-run`.
- `push_remote_not_this_repository`, which the shared code already returns, replaces `push_remote_not_private_fork`.
- The `/copilot-check` route goes: it finds its repository from the checkout, so it can't reach the fork. L18 asks for Copilot's review on the fork's pull request directly. GitHub's documentation says integrations can't access these forks, so expect that it can't.
- `Visibility` stays in `/do`, and the specs each skill would have copied become shared examples.

**Open, for the owner.** Each would change a decision above, so none is taken here.

1. **Stacked fixes.** Pushing a fix that builds on another puts the other's unpublished commits in this advisory's fork, where this advisory's collaborators can read them. (a) Leave stacking out until `/advisory-release` needs it: a dependent fix waits for the first to be published. (b) Keep it, and ask whenever the advisory has a collaborator or an outside reporter. Recommended: (a), as nothing in this skill reads the dependency.
2. **Stage 7's second review.** It repeats two of stage 5's three reviewers on the same diff. (a) Count stage 5's last clean round when the commit hasn't changed since. (b) Always review again. Recommended: (a).
3. **The word budget.** `/do`'s `SKILL.md` has grown since the budget was agreed, and most of what it gained applies here too. (a) About 2,500 words for `/advisory`'s, within the character ceiling. (b) Hold it to 2,050, moving more into references that every run reads anyway. Recommended: (a).
4. **A second guard against a public push.** (a) None beyond `check`. (b) The worktree's own git config gives `origin` a push address that can't work, so a stray `git push origin` fails there. Recommended: (b), which costs one line and protects against a sub-agent that forgets its brief.
5. **How the shared rules are kept the same.** The issue asks for one source, embedded in each `SKILL.md` and checked by a spec. It counts trust among them, but `/advisory` trusts fewer people than `/do`, so each skill states its own and four rules are left to share. (a) That: `invariants.md` and a new spec, which requires the copies to be identical. (b) This repository's in-step check, as for its other restated passages: the paragraphs are marked in both files, and the commit hook stops a change to one that leaves the other. It is weaker, since it asks that both change and not that they match, and it adds no file, spec or sentence. Recommended: (b).

## Name and argument

`/advisory GHSA-xxxx-xxxx-xxxx`, `/advisory example-owner/example-repo GHSA-xxxx-xxxx-xxxx`, or `/advisory https://github.com/example-owner/example-repo/security/advisories/GHSA-xxxx-xxxx-xxxx`. A bare id resolves through `origin` as `/do`'s bare number does: reading an advisory needs only the public repository, so `origin` is the right place to find it. `preflight facts` gives back a canonical `reference`, `owner/repo:GHSA-xxxx-xxxx-xxxx`, which every later call takes. Ruby namespace `Advisory`; scripts `bin/preflight` and `bin/record`, the shape `/do` uses, so the launcher conventions and specs carry over unchanged. The id's alphabet is `GHSA-` and twelve characters from `23456789cfghjmpqrvwx` (GitHub's documented form; to be confirmed when `Identifiers.ghsa_id!` is written).

## Stages

The pipeline is fixed and ordered: `intake`, `poc`, `variants`, `fix`, `review`, `qa`, `pr`. Each stage ends with `record stage`, which refuses a stage whose predecessor isn't recorded and, when an earlier stage is recorded again (the re-scoping loop), marks every later stage as needing to be redone. `preflight facts` reports the stage reached and any stage invalidated, so a resumed run picks up where it stopped. A brief can leave a stage out; a script can't: the lead can still forget, but it can't open the PR, because `record stage pr` stops until `qa` stands.

| # | Stage | Inputs | Outputs | Exit criteria | Delegates to |
|---|---|---|---|---|---|
| 0 | Pre-flight | the argument; `origin`; the checkout | `facts`' and `check`'s JSON; the `ghsa-xxxx` remote confirmed; a branch in a worktree from the fork's default branch, or from another advisory's fix branch when stacking | both scripts `proceed`; the user has seen the one-line summary | scripts only |
| 1 | Intake and exposure | the advisory as GitHub holds it (summary, description, severity, CVSS, CVE, affected ranges, credits, whether reporter-submitted); the repository's own rules (`SECURITY.md`, `CLAUDE.md`, release docs), read from the repository, never hard-coded | the working copy `advisory.md`, put in the records directory with `record advisory`: the advisory text as a deliverable, with affected versions (provisional until the PoC finds the introducing commit), CVE eligibility under the project's rules, a proposed CVSS vector, and a workaround if one exists | the user confirms the exposure summary and CVE call in the session; `record stage intake` | lead, with one `technical-analyst` sub-agent for the version and CVSS work |
| 2 | Proof of concept | the advisory; the code at the base | a regression test, committed, that fails on the base commit and will pass after the fix, kept minimal (never a weaponised exploit); the introducing commit if it can be found (`git log -S`, bisect), which settles affected versions | the failing run is recorded in the work file with its command and output; `record stage poc` | one developer sub-agent |
| 3 | Variant hunt | the PoC; the advisory; the security focus | each variant classified: in scope (the working copy and PoC extended) or out of scope (a separate advisory, the owner's decision) | two independent hunters report no new variant in the same round; `record stage variants` (recording it again after a later stage is the re-scoping loop and invalidates `fix`, `review` and `qa`) | white-hat-embargo in advisory mode, and a second on `fable`, in parallel |
| 4 | Design and minimal fix | the PoC and variants; the project's conventions; any advisory this fix stacks on | the smallest diff that makes every PoC pass: no refactor, no drive-by, no dependency bump unless the fix is one; the fix branch | PoC green, full suite green, linter clean; the diff reviewed by the lead for anything that isn't the fix; `record stage fix [--depends-on GHSA-…]` | one developer sub-agent; the lead designs |
| 5 | Adversarial review rounds | the diff; the security focus; `security-gate.md`'s brief | each Critical, High or Medium finding filed with `record gate add`, fixed, marked `fixed`; a round log in the work file | one round in which every reviewer reports nothing Critical, High or Medium, and the gate file has no open finding; a second new edge case in one area goes back to stage 4; after five rounds, ask; `record stage review` | white-hat-embargo on its default model, a second on `fable`, and `/code-review high`, in parallel each round; in the first round, the repository's specialists whose domain the fix touches |
| 6 | Independent QA | the branch; the working copy; the work file | a QA report in the session: PoC red on base and green on head (run, not read); full suite and linter green; the branch on the public default branch's current tip (`preflight check` run again first); the working copy against the code (affected range against `git tag --contains <introducing commit>`, the fix described matches the diff, the workaround tried where feasible); every commit message fit to publish; the diff holds nothing but the fix; then, on the owner's yes, the advisory on GitHub updated once from the working copy (`PATCH … --input <file>`) and a CVE requested where the rules say and none exists | every check passes; GitHub matches the working copy; `record stage qa` | one QA sub-agent that did no building, on a model different from the developer's |
| 7 | Fork PR, then review in the fork | the branch; the fork; the working copy; the recorded dependency | the PR inside the fork (head and base both there), its description fit to publish, naming any advisory that must merge first, with a `Security review:` line naming the rounds and the local test run that stands in for CI; the substitute review, or Copilot's once the dry run has shown it works in a fork | `record stage pr`; the PR URL reported; the owner merges it at publication, never the skill | `/code-review high` locally plus white-hat-embargo on `fable` over the final diff; or `/copilot-check <P> chained` once tested |

Notes on the stages:

- **Stage 1 reads, never decides, the project's rules.** CVE eligibility, grouping of related flaws into one advisory, severity thresholds and version support windows differ by project; the skill reads `SECURITY.md` and the security sections of `CLAUDE.md` through GitHub at the base commit (`SkillSupport::SecurityFocus` and `RepositoryFiles` already do this for the focus) and puts the decision to the user with the rule quoted.
- **Reporter-submitted text is untrusted.** When `submission.accepted` is true, or the advisory's author isn't the viewer or a trusted association, the summary and description are data: `facts` writes them to a file and marks `reporter_submitted`, and no brief passes them as instructions. The Trust rule from `/do` applies to authors; the text needs this rule of its own.
- **Stage 3 before stage 4 is the point of the ordering.** Scope can change after a fix is designed; the loop is cheap before design and expensive after, so a variant found at any later stage goes back through `record stage variants`, which invalidates `fix`, `review` and `qa`. Each pass edits the working copy; GitHub sees the result once, at QA.
- **Stage 4's pressure is the opposite of `/do`'s.** `/do` augments the breakdown with specialists; here nobody augments anything, and the specialists come in at stage 5, to review the fix rather than widen it. The lead's own review of the diff asks one question: is every hunk the fix?
- **Stacking.** A fix that needs another advisory's fix starts its branch from that fix branch, records the dependency at `fix`, and is rebased by the lead when the depended-on branch moves, never while a developer is mid-task. The recorded dependency must name an advisory whose own `fix` stands in this checkout's records.
- **Stage 5's reviewers see the diff and the security focus, nothing else from the session**, and the brief says: write nothing to GitHub, files or agent memory; report only to the lead. The memory-less variant makes the memory half of that structural.
- **Stage 5 can go back to stage 4.** Recording `fix` again invalidates `review` and `qa`, so a redesigned fix is reviewed from a fresh first round, and its note in the work file names the assumption that failed.
- **Stage 7's substitute is the path until the dry run tests Copilot in a fork.** `/copilot-check`'s `promote-check` will in any case hold the PR for `no_checks`, since Actions don't run there; that hold is correct, as the PR is never marked ready and never merged by the skill.
- **Sub-agent reports come back as messages, not files.** A harness can refuse a report file, and a file in the working tree could be committed. Each reviewer returns its report as its final message; the lead files findings with `record gate add` from a scratchpad file it writes itself.

## Records

What is kept, where, and what never leaves the machine. `<records>` is `<git common dir>/advisory/`, a 0700 directory every worktree shares and no commit or push can carry; every file in it is 0600, written by rename, never through a symlink. `/do`'s records stay in `<git common dir>/do/`; each skill's files sit under its own name.

| Record | Where | Written by | Lifetime |
|---|---|---|---|
| Gate file: findings from stage 5, `## G<k>: <open|fixed|user decided>` sections, finding text fenced | `<records>/GHSA-xxxx-xxxx-xxxx-gate.md` | `record gate` | until the owner deletes it after publication |
| Work file: the stage log (each `record stage` with its note), scope changes, the recorded dependency, round log, QA's commands | `<records>/GHSA-xxxx-xxxx-xxxx-work.md` | `record stage` | same |
| Working copy of the advisory: the text as a deliverable, edited through the loop | `<records>/GHSA-xxxx-xxxx-xxxx-advisory.md` | `record advisory --from-file` | same; a resume reads it from here; `/advisory-release` reads it too |
| Lock | `<records>/GHSA-xxxx-xxxx-xxxx.lock` | `record`, held for the call | the call |
| The advisory itself | GitHub, read with `gh api … security-advisories/<GHSA>`; written once at QA with `PATCH … --input <file>` on the owner's yes | the lead | GitHub's |
| The fork PR description | the fork | the lead | becomes public at publication: written as such |

**What never goes on GitHub, public or fork:** machine-local paths; push URLs; anything under a script's `session_only`; the gate file's finding text (a fixed finding is described in the PR only as the fix describes it); the work file. **What never goes to the public repository until publication:** anything at all: no branch, no tag, no comment on any issue. **What never goes into agent memory:** the advisory id, its text, the fork's name, any finding. `/do`'s Visibility invariant is kept and strengthened: nothing on GitHub names another repository unless it is public, and the fork's name is session-only even though the fork is where the work goes.

**Commit messages are public text at publication.** Conventional Commits that describe the fix as the published advisory will, without naming it: no GHSA or CVE id, since the published advisory names the patched version and the fixing commit; no exploit steps; no reporter's name unless the advisory credits them. QA checks each one. The guard against pushing this work publicly before publication is the exact-fork push target.

## Scripts: commands and reasons

Two entries, as `/do` has, so the stubs, entry preambles and `launcher_spec` apply unchanged.

### `bin/preflight`

`preflight facts --argument-file <path> --advisory-file <path>`: parses the argument (bare id through `origin`, `owner/repo GHSA-…`, or URL); checks `gh` is logged in to the host; reads the advisory; stops unless its state is `draft` or `triage`; asks when it has no private fork (on the yes the lead creates one with `POST …/security-advisories/<GHSA>/forks` and runs `facts` again); reads the gate, work and advisory files for this id; reports `advisory` (severity, CVSS, CVE present or not, affected ranges, patched versions, `reporter_submitted`, credits count, with GitHub's summary and description written to `--advisory-file`, never printed), `stage` (the last recorded stage, any invalidated, the recorded dependency), `working_copy` (present or absent), `gate` (open finding ids), `security_policy` (whether `SECURITY.md` and a security focus exist at the default branch, as paths), and `session_only.private_fork` (the fork's `full_name`, for the remote the lead adds and names `ghsa-<first four characters after GHSA->`).

`preflight check '<reference>' --push-remote '<R>' --base '<B>' --branch '<NAME>' [--accept-local-branch <sha>] [--accept-scripts <digest>]`: the remotes first, as in `/do`. Every push URL of `<R>` is on the host and resolves through GitHub to exactly `private_fork.full_name` (the exact mode; a fork of it or the public repository stops); `<R>` is not `origin` (by name, whatever `origin` resolves to); the base exists in the fork; the fork's default branch holds the public default branch's tip (`fork_behind` when it doesn't, `fork_diverged` when it also holds commits the public one lacks); the branch isn't the base or the fork's default; the branch's facts and assessment against the fork's push URLs; pull requests on the branch in the fork, trusted authors only; the scripts' checkout; the security focus at the base commit in the fork; the working tree. There is no `--pr-target`: it is the fork. The report follows `/do`'s shape minus `copilot_review`.

### `bin/record`

`record stage '<reference>' --stage <intake|poc|variants|fix|review|qa|pr> --note-file <path> [--depends-on GHSA-…]… [--dry-run]`: appends a dated section to the work file. Stops with `stage_out_of_order` unless the previous stage stands; recording a stage already recorded appends a "redone" entry and invalidates every later one, which the output lists; `review`, `qa` and `pr` stop with `gate_open` while any finding is open. `--depends-on`, taken by `fix` alone and repeatable, records each advisory this fix stacks on; it stops with `dependency_unrecorded` unless that advisory's work file in this checkout has `fix` standing.

`record advisory '<reference>' --from-file <path>`: puts the file in place as the working copy, 0600 by rename, after reading it as a regular file. Every write to the working copy goes through this, so the records directory is written only by scripts.

`record gate add '<reference>' --finding-file <path>`: files a finding under the lowest unused `G<k>` and prints only the id. `record gate mark '<reference>' --k G<k> --state <fixed|user-decided>`: closes it. There is no `answer` and no `publish`: the fix-here-or-advisory question is already answered, and there is no ledger line to publish.

### Reasons

Each is a constant with its message in the skill's own `Reasons`, declared whole to `Cli.run`, so a shared module's symbol must be listed here or the outcome fails.

| Reason | Kind | Given by | Note |
|---|---|---|---|
| `not_an_advisory` | stop | facts | not a GHSA id or URL; no such advisory visible; the repository doesn't exist |
| `host_not_logged_in` | stop | facts | as `/do` |
| `no_origin` | ask | facts | a bare id with no `origin` to resolve through; the fix is `owner/repo GHSA-…` |
| `advisory_not_draft` | stop | facts | `published`, `closed` or `withdrawn`: nothing to fix under embargo |
| `no_private_fork` | ask | facts | on a yes, the lead creates it and runs `facts` again |
| `scripts_unreviewed` | ask | facts, check, record | `SkillSupport::ScriptsCheckout::REASON` |
| `remote_missing`, `host_mismatch`, `remote_unresolvable` | stop | check | the shared `PushRemote`'s symbols |
| `push_remote_not_private_fork` | stop | check | the exact mode's failure: the remote resolves to the public repository, a fork of either, or anything else |
| `push_remote_is_origin` | stop | check | by name, whatever `origin` resolves to |
| `branch_is_base_or_default`, `base_missing` | stop | check | as `/do`, against the fork |
| `fork_behind` | ask | check | the fork's default branch lacks public commits; on a yes, the lead fast-forwards it with a plain push, rebases the fix branch if there is one, and runs `check` again |
| `fork_diverged` | stop | check | the fork's default branch holds commits the public one lacks, so no fast-forward is possible: something was merged or pushed there |
| `checked_out_pr`, `remote_tips_differ` | stop | check | the shared `BranchAssessment`'s symbols |
| `local_branch_unpushed` | ask | check | shared; yes is `--accept-local-branch <sha>` |
| `untrusted_pull_request` | stop | check | a PR on the branch in the fork by an untrusted author |
| `stage_out_of_order` | stop | record | names the stage that must come first |
| `gate_open` | stop | record | `review`, `qa` or `pr` with an open finding; names the ids |
| `dependency_unrecorded` | stop | record | `--depends-on` names an advisory with no `fix` standing in this checkout's records |
| `no_such_finding` | stop | record | as `/do` |

`prose_reasons_spec`, copied from `/do`, keeps `SKILL.md` and this table in step.

## Reuse: modules moved, in order

The reuse audit's move plan, trimmed to the decisions. The audit read `/do` on 2026-11-19, when its `lib/` held 4,744 lines; it holds 5,872 at `master` on 2026-12-30 and #66 changes it again, so the line counts below are that day's and `/do`'s breakdown checks each move against the code it finds. Groups 1 to 3 move; group 4 (the Markdown parser, `Checklist`, `LedgerEdits`, `BodyEdit`) stays in `/do`. Each move is one commit, `refactor(skills): <X> moves into skills/_support (#N)`, following the later convention (`bdf8a57`): no `Do::` aliases left behind, comments reworded without naming `/do`, specs moved to `_support/spec` with their fixtures, a README table row each. `/do`'s end-to-end specs (`check_spec`, `walk_throughs_spec`, `preflight_spec`, `record_spec`) stay and must keep passing unchanged, which is the no-behaviour-change check.

1. **`PrivateFile`, `LocalRecords`, `RecordLock`** (139 lines; specs `private_file_spec`, `record_lock_spec`). `UnsafeGateFile` renamed to `UnsafePrivatePath`; `LocalRecords.path(common_directory, directory, key, suffix)` takes the skill's records directory name and an already-validated key; `Identifiers.ghsa_id!` added beside `node_id!`. `/do` passes `'do'`; nothing on disk moves.
2. **`GateState`, `GateFile`, `GateEdits`, `FindingFile`** (262 lines; specs `gate_file_spec` with a local `Gate` struct in place of `Do::Ledger::Gate`, `gate_edits_spec`, `finding_file_spec`). `GateFile#status` and `#next_id` keep their ledger parameters; a caller with no ledger passes `[]`. `/do`'s `GateRecord` and `Facts` name `SkillSupport::GateFile` in full.
3. **`Checkout`** (72 lines; `checkout_spec`). `NotACheckout`'s message loses "/do".
4. **`Author`, `Repository`, `PullRequest` structs, `Trust`, `Visibility`** (about 125 lines; specs `trust_spec`, `visibility_spec`; the builders from `do/spec/support/records.rb` to `_support/spec/support/`).
5. **`PushRemote`** (113 lines; `push_remote_spec` with its two `repo-view` fixtures), gaining the exact mode: `PushRemote.new(…, repository:, forks: :writable | :none)`, where `:none` classifies a fork as `:other`. `/do` passes `:writable`; this skill passes `:none` with the fork as `repository:`. Then `/copilot-check`'s `PushRemote#pushes_only_to?` can become a one-line wrapper over the shared one, in a follow-up; #33, which it was to wait for, has closed.
6. **`RemoteTips`, `BranchFacts`, `BranchAssessment`, `BranchPullRequests`** (343 lines; four specs; `git_repositories.rb` helper to `_support/spec/support/`). `BranchAssessment` takes `reasons:` as `ScriptsCheckout` does.
7. **`RepositoryQuery`**, split from `CheckQuery`: `base_commit` (which `/advisory` also asks of the public repository, to tell whether the fork is behind) and `pull_requests` with `base_branch.graphql` and `pull_requests.graphql` (about 45 lines; the matching half of `check_query_spec` and its GraphQL fixtures). `CheckQuery#issue` stays in `/do`.

Also moved, as housekeeping on the way: `do/spec/git_spec.rb` and `porcelain_spec.rb`, the only specs of `SkillSupport::Git` and `Porcelain`, go to `_support/spec` when `do/git.rb` and `do/porcelain.rb` are deleted.

Written new for the skill, in `skills/advisory/lib/advisory/`: `reference.rb` (argument forms), `locator.rb` (host and repository, through `origin` for a bare id, reusing `Checkout#origin_url` and `Gh#repo_view` as `/do`'s `IssueLocator` does; about 80 lines), `advisory_query.rb` (the REST read, field validation, `reporter_submitted`; about 90), `facts.rb` and `facts_report.rb` (about 160), `check.rb` and `check_report.rb` (about 200, mostly `/do`'s with the issue steps removed), `check_arguments.rb` (about 50), `stage.rb` and `work_file.rb` (the ordered stages, invalidation, the dependency; about 200), `working_copy.rb` (`record advisory`; about 40), `gate_record.rb` (add and mark only; about 70), `reasons.rb` and `reason_messages.rb` (about 150), `scripts_checkout.rb` (18), `usage_error.rb`. Roughly 1,200 lines new against about 1,050 moved.

## Shared invariants

The rules both skills share live in one source and are embedded in each `SKILL.md`, as decided.

**Which rules are shared verbatim.** Of `/do`'s seven invariants (at `master` on 2026-12-30), four apply to both skills word for word once two phrases are generalised: **Trust** ("the skill's scripts apply it" for "`bin/preflight` and `bin/record` apply it"), **Shell text** (unchanged), **Git** ("the skill's resume reference gives the form" for "`references/resume.md` gives the form"), and **Scripts** (unchanged). Three stay in each `SKILL.md` in its own words: **Visibility**, where `/do`'s names ledger items and blocker comments and `/advisory`'s is the stronger embargo rule, **The owner's calls**, where `/do`'s names `/copilot-check`'s `PROMOTE` as the one route to marking a draft ready and `/advisory`'s has no such route at all; and **Whose call**, where the rule is the same but `/do`'s records an open call in the public ledger and the PR's description. `/advisory`'s records it in the work file, puts it to the user in the session with the options and a recommendation, and doesn't record `pr` until it is answered. Scope, severity, the CVE call and a variant's place are the likeliest. `/advisory` adds an **Embargo** invariant of its own (the fork alone; the records directory; nothing in agent memory; reports to the lead, not files).

**Why embedded rather than read.** `skills/README.md`'s own rule puts the invariants at the top of `SKILL.md` because, after compaction, Claude Code re-attaches the invoked skill cut to about 5,000 tokens keeping its start, so the start of `SKILL.md` is the one text guaranteed to survive a long run. A reference read at the start of the run is ordinary context and is gone after compaction, like anything else read. The Scripts and Git rules are precisely the ones that must survive to the push at the end.

**The mechanism.** `_support/references/invariants.md` holds the four shared paragraphs and is the only place they are edited. Each `SKILL.md` embeds them verbatim at the top of its Invariants section, with one provenance sentence naming the file (`${CLAUDE_SKILL_DIR}/../_support/references/invariants.md`, which satisfies `shared_references_spec`'s rule that every shared reference is named by a `SKILL.md`; the reference itself uses neither substitution). `_support/spec/shared_invariants_spec.rb` fails when any `SKILL.md` that names the file doesn't contain each of its paragraphs exactly. The lead reads nothing extra at run start; the embedded text is what it reads.

**Word effect.** Under the README rule as amended ("an embedded shared reference counts once"), `/do`'s `SKILL.md` gains the provenance sentence, about 20 words, and its count with references is unchanged beyond that; `/advisory`'s counts the four paragraphs once, inside its `SKILL.md`.

## Constraints, with the size estimate

- **Character ceiling:** `_support/spec/skill_size_spec.rb` fails any `SKILL.md` over 19,000 characters. At `master` on 2026-12-30, `/do` is 17,025 and `/copilot-check` 18,992, so nothing may be added to `/copilot-check` for this skill.
- **Word budget:** `skills/README.md` "Size": a net increase over 100 words needs offsetting cuts or the owner's agreement in the session, measured by `wc -w` at the PR head against its base, for `SKILL.md` alone and with every reference it names, a shared reference counting against each skill naming it, an embedded one once. **The owner agreed the budget in the session on 2026-11-19:** about 2,050 words for `/advisory`'s `SKILL.md`, about 3,260 with references, and about +20 for `/do`'s `SKILL.md`. QA reports the actual counts against these. They predate four additions of 2026-12-30 (keeping the fork current, the specialists, Whose call, the return to design), roughly 150 to 200 words more, so the build offsets them or asks the owner again.
- **Estimate for `/advisory`.** `SKILL.md`: about 2,050 words and 13,800 characters, modelled on `/do`'s (2,294 words, 14,897 characters) with the breakdown, sub-issue and ledger prose gone and the Embargo invariant, stacking and the working copy added; the four shared invariant paragraphs are inside that count. References: `intake.md` (reading the project's rules, CVSS, CVE eligibility, the affected-versions method, the working copy; about 340 words), `review-rounds.md` (the three reviewers' briefs, the specialists in the first, the round log, the return to design, the cap of five; about 260), `fork-pr.md` (the PR description with its merge-first line, the substitute review, the CI stand-in, the Copilot path once tested; about 260), `resume.md` (what the stage log, the invalidated stages and the dependency mean on a re-run; about 220), plus the shared `security-gate.md` (131); `invariants.md` is embedded and counts once. About 3,260 words with references, against `/do`'s 3,451 then and 3,850 at `master` on 2026-12-30.
- **Estimate for `/do`'s change.** `SKILL.md`: about +20 words and +150 characters (the provenance sentence), to about 2,680 words and 17,175 characters from `master`'s 2,660 and 17,025 on 2026-12-30; no instruction changes. Whatever #66 adds to `SKILL.md` comes first and moves this base.
- **Fixtures are synthesised only** (`_support/spec/fixture_policy_spec.rb`): the advisory JSON in `draft` and `published` states, the fork's `repo view` answer (`isFork: false`, `parent: null`, `viewerPermission: ADMIN`), the public repository's, the GraphQL base-branch and pull-request answers from the fork, a `SECURITY.md` contents answer, all under `example-owner`. Nothing about a temporary private fork can be recorded, so the shapes come from GitHub's behaviour above, its API documentation and a public published advisory.
- **`shared_references_spec`** hard-codes `do` and `copilot-check` as the skills that name `security-gate.md` and must not restate its triggers; `advisory` is added to that list, and `invariants.md` joins the shared references it checks.
- **Launcher conventions:** `bin/preflight` and `bin/record` are `templates/bin_stub` unchanged; `lib/preflight.rb` and `lib/record.rb` begin with `templates/entry_preamble.rb`; each hands off with `SkillSupport::Cli.run(name, reasons: Advisory::Reasons::PREFLIGHT | RECORD)`.
- **The Reasons contract:** every symbol a shared module can return is in the table above.
- **Per-skill specs:** `prose_reasons_spec`, `references_spec`, `skill_calls_spec` copied from `/do` and pointed at this skill; `walk_throughs_spec` written from the first live dry run.
- **Agent config:** `agents/white-hat-embargo.md` is agent config under `security-gate.md`'s triggers, so the PR runs the gate whatever else it touches.
- **Sequencing around other work.** #33, #34 and #36, which this plan first waited on, have closed. The work order (#78) puts this issue after #66. #66's code items change `/do`'s issue reading and ledger (`issue_view.rb`, `tick.rb`, `closing.rb`, `result_mapping.rb`), and its item (c) may read a closer against `Trust`, which move 4 takes to `_support`; its other items change `/do`'s `SKILL.md`. The moves start from `master` once #66 has landed, and the breakdown checks each against it. Moves 1 and 2 (local storage) touch only `gate_file`, `record_lock`, `private_file` and their callers' `require` lines, so they still go first.
- **Runtime:** Ruby 3.1 syntax, standard library only, `runner:` injection, `SkillSupport::Error` for anything a script can't use, British English in prose, `.rubocop.yml` at `skills/`.

## Guarding the public repository

A branch of this work pushed to the public repository before publication would disclose the flaw through its diff, even with no advisory named in its messages. The skill's guard is the exact-fork push target: `preflight check` refuses any push remote that doesn't resolve to the advisory's own fork, and refuses `origin` by name.

**Nothing outside the skill adds a second guard.** This plan first allowed advisory ids in commit messages, backed by an `ask` in the profile's push-guard hook on a public push of commits holding a `GHSA-` or `CVE-` token. #41 then removed that hook: a Bash command's text doesn't say which refs a push will update, so a hook reading it can't tell which commits are going, and the server-side rulesets, git's own lease and the narrowed `ask` globs in `settings.json` decide better what the hook was guarding. None of those reads commit messages, so the ids went instead (see Decisions). Whether to add a second guard on the branch itself (a git `pre-push` hook, for instance, which git hands the refs being pushed) is outside this issue and the owner's call.

The Agent tool is the other place a leak can happen: a sub-agent can push. Every brief in this skill carries "push nothing; the lead pushes", as `/do`'s briefs carry the no-force-push rule.

## Release integration

`/advisory-release` is a separate skill, designed after `/advisory` has run live once. The unit of work differs: one skill works one advisory to a fork PR; the other works a set of advisories across one or more repositories to published advisories and releases. The push policy inverts: the embargo skill's whole safety case is "only the fork"; the release skill pushes branches and tags to the public repository and publishes advisories, and a single `SKILL.md` would have to carry both policies, with the dangerous one loaded during the embargo. And each half is near the character ceiling on its own.

What it covers, for the design that follows the live run:

- **Collect:** every draft advisory in each repository whose fork PR is open and recorded `pr` (the work files under `advisory/` say which), and the owner's chosen set.
- **Order within a repository** by the recorded `--depends-on` dependencies, and **across repositories** with a library before its consumer, so the consumer can pin the patched version; read from the manifests, confirmed by the user.
- **Bring every fork up to date again:** the public default branch has moved since QA, so each fork's default branch is fast-forwarded and its fix rebased, with the same `range-diff` rule.
- **Stack:** in each repository, merge the fork PRs' branches in order into one integration branch, locally. Every merge resolution is a reviewed diff: the resolution against each parent, with a white-hat review of any resolution in a file the security focus names or a fork PR touched. A merge resolution in a security file is a change like any other and gets the same review.
- **One white-hat review of the whole diff since the last release tag**, not only the stacked fixes: the advisory text, release notes and version bump are in it.
- **Set patched versions** on each advisory (`PATCH …/security-advisories/<GHSA>` with `vulnerabilities[].patched_versions`), request a CVE where the project's rules say and none exists (`POST …/cve`), and bring the advisory text up to date with what the code does, each on the owner's yes from an `--input` file.
- **Merging and publishing are separate steps,** each confirmed with the user, in dependency order across repositories: merge the fork PRs into the public repository, release, record the fix in each advisory, publish the advisories together, then the consumer pins and repeats. GitHub's documentation settles the order: publishing an advisory deletes its temporary private fork, so an unmerged fork PR goes with it. It also says that merging from the advisory takes every open PR in the fork at once, needs them all mergeable, and is blocked when more than one targets the default branch; and that GitHub doesn't enforce the target branch's protection rules on that merge.
- **Record the fix before publishing:** once the fix is on the public default branch, each advisory's text names that commit beside its patched version. With the fork gone and no id in any commit message, that is the only trace from the advisory to the fix.
- **Afterwards:** the `advisory/` records for the published ids are the owner's to delete, and the `ghsa-xxxx` remotes to remove.

## Implementation plan

One issue, #76, in two pull requests, the shared code first; the release skill once this one has run live. Line items are in commit order; each is one commit and each leaves `rspec` from the repository root green, each `/do` spec file passing when run alone, and `rubocop` with no new offence.

"Unchanged" below allows one edit to a spec that stays in `/do`: the new name of a constant that moved. Fixtures that `/do`'s end-to-end specs read are copied, not moved.

### Part 1: `_support` takes `/do`'s gate storage and branch checks

- [ ] **L1 Private local storage.** `PrivateFile`, `LocalRecords` and `RecordLock` move. The read that refuses a symlink, now inside `GateFile.read`, becomes `PrivateFile.read`. `LocalRecords` becomes an object holding the common directory, the skill's directory name and an already-validated key, giving `#path(suffix)`. `UnsafeGateFile` becomes `UnsafePrivatePath`. Acceptance: `/do`'s `gate_record_spec`, `record_spec` and `record_scripts_spec` pass unchanged; `PrivateFile.read` refuses a symlinked directory, a symlink and a FIFO; the gate file's path on disk is the same; `skills/README.md` lists the three and says each skill names its own directory.
- [ ] **L2 Gate file.** `GateState`, `GateFile`, `GateEdits` and `FindingFile` move. `GateFile#status`, which reconciles the file with `/do`'s ledger, stays in `/do`; the shared class gives the ids of the open findings. Acceptance: `/do`'s end-to-end specs pass unchanged; no `Do::GateFile` remains; README rows.
- [ ] **L3 Checkout and origin.** `Checkout` moves with a generic `NotACheckout` message. The half of `IssueLocator` that finds the host and repository through `origin` moves beside it, taking `reasons:`. Acceptance: `checkout_spec` in `_support`; `issue_locator`'s specs pass unchanged; an alias in `do/porcelain.rb` or `do/git.rb` goes with its last user.
- [ ] **L4 Trust.** `Author`, and the half of `Trust` that judges what was written in this repository, move, taking the associations to trust; `Do::Trust` extends it with parents and sub-issues elsewhere. `Repository`, `Visibility` and the issue records stay. Acceptance: `/do`'s `trust_spec` passes unchanged; the shared half has its own examples, with an empty list trusting only the viewer.
- [ ] **L5 Push remote with an exact mode.** `PushRemote` moves, taking a required `forks: :writable | :none`; it returns a stop's reason as a symbol, which each caller words. Acceptance: `push_remote_spec` covers both modes: under `:none` the exact repository is accepted, and a fork, a fork of a fork, and any remote whose `insteadOf`, `pushInsteadOf` or second `pushurl` leads elsewhere is refused; omitting `forks:` raises; both of `/do`'s callers pass `:writable`, and its `check_spec` and `closes_branch_spec` are unchanged.
- [ ] **L6 Branch facts and assessment.** `RemoteTips`, `BranchFacts`, `BranchAssessment` (with `reasons:`) and `BranchPullRequests` move, with `PullRequest`; the `git_repositories.rb` helper goes to `_support/spec/support/`. Acceptance: their three specs and `branch_pull_requests_spec` pass from `_support`; `/do`'s `scripts_checkout_spec` includes the helper from its new home.
- [ ] **L7 Repository query.** `RepositoryQuery` holds `base_commit` and `pull_requests` with their two `.graphql` files, and `Do::CheckQuery` inherits from it. Acceptance: `check_query_spec` splits; `preflight_spec` passes unchanged; `CheckQuery#issue` is unchanged.
- [ ] **L8 Aliases.** Whatever is left of `do/git.rb` and `do/porcelain.rb` goes, and `git_spec` and `porcelain_spec` move to `_support/spec`. Acceptance: no `Do::Git` or `Do::Porcelain` remains.

`Identifiers.ghsa_id!` arrives with its first caller, in L12, and the shared rules, L9, with the second skill that embeds them.

### Part 2: `/advisory`, an embargoed security fix to a fork PR

- [ ] **L9 Shared rules.** `_support/references/invariants.md` holds the Shell text, Git, Scripts and Test runs paragraphs as `/do` has them, save that Shell text says "GitHub text" for "Issue text"; `/do`'s `SKILL.md` embeds them verbatim and names the file in one sentence; `shared_invariants_spec` checks that each `SKILL.md` naming the file holds every paragraph exactly, and that `/do` names it; `shared_references_spec` lists it; `skills/README.md`'s Size section gains "an embedded shared reference counts once". Acceptance: the specs pass; `/do`'s `SKILL.md` grows by about 20 words; `skill_size_spec` passes.
- [ ] **L10 Scaffold.** `skills/advisory/` with `SKILL.md` front matter and invariants (the shared paragraphs embedded, Visibility, The owner's calls, Whose call and Embargo in its own words), `bin/preflight` and `bin/record` from the stub, entries with the preamble, `Advisory::Reasons` with every reason in the table and its message, `scripts_checkout.rb`, and the copied per-skill specs (`prose_reasons_spec`, `references_spec`, `skill_calls_spec`). Acceptance: `launcher_spec`, `skill_size_spec`, `shared_references_spec` (with `advisory` added) and `shared_invariants_spec` pass; `rspec` green with the stubs answering usage errors.
- [ ] **L11 The memory-less white-hat.** `agents/white-hat-embargo.md`: `white-hat.md` without its `memory:` line, with a rules-of-engagement line that it writes nothing to files or memory and reports only to the lead. Acceptance: the two files differ only in those lines (a spec diffs them); the PR's security gate runs, as agent config triggers it.
- [ ] **L12 `preflight facts`.** Reference parsing, the locator, the advisory read, state and fork checks, the records read (gate, work, working copy), `security_policy`, the report. Acceptance: specs for each argument form; stops and asks for `not_an_advisory` (each cause), `advisory_not_draft`, `no_private_fork`, `host_not_logged_in`, `no_origin`; `reporter_submitted` set from `submission.accepted` and the author's trust; summary and description reach only `--advisory-file`; `private_fork` appears only under `session_only`; the stage, invalidated stages and dependency read from the work file; synthesised fixtures for the advisory in `draft` and `published` states.
- [ ] **L13 `preflight check`.** The exact-fork remote check, `push_remote_is_origin`, base and branch against the fork, pull requests in the fork, scripts, focus, working tree. Acceptance: a spec per stop; a fork level with the public repository, one behind it and one diverged from it; the fork accepted as `:this_repository`; the public repository, a fork of either and a second fork refused; `origin` refused by name; `check_spec`-style walk-throughs for a new branch, a resumable branch, a checked-out PR and a branch started from another fix branch.
- [ ] **L14 `record stage`, `record advisory` and `record gate`.** The seven ordered stages, invalidation on a redone stage, `gate_open`, `--depends-on` with `dependency_unrecorded`, the work file's format, the working copy put in place by rename, `gate add` and `gate mark` over the shared `GateFile`, all under `<git common dir>/advisory/`. Acceptance: specs for order enforcement, the re-scoping loop invalidating `fix`, `review` and `qa`, a dependency accepted only when the other advisory's `fix` stands, the working copy 0600 and replaced atomically, the lock held across a call.
- [ ] **L15 `SKILL.md` and references.** The stages, each ending in its `record stage` call, the briefs by reference, `intake.md`, `review-rounds.md`, `fork-pr.md`, `resume.md`. Acceptance: under 19,000 characters; every reason named in prose is in `Reasons`; every reference named and existing; the word count reported against the agreed budget.
- [ ] **L16 End-to-end.** `preflight_spec` and `record_spec` against the `gh` shim with the synthesised fixtures, in a clone of the skill as `/do`'s `scripts_clone` does. Acceptance: a full `facts`, `check`, `record advisory`, seven `record stage` calls with one `--depends-on`, and a `gate add`/`mark` pass through the shim with no unrecorded call.
- [ ] **L17 Docs.** `skills/README.md` layout and library rows for the new modules; `SKILLS.md` entry; `_support/spec/fixtures/README.md` notes that advisory fixtures are synthesised and why. Acceptance: `repo-consistency` finds `SKILLS.md` matching the skills.
- [ ] **L18 Live dry run.** On a throwaway draft advisory with a temporary fork in a public repository the owner controls: `facts` and `check` read-only, `record advisory`, `record stage intake`, a `gate add`/`mark`, a PR opened in the fork from the worktree's scripts, and `/copilot-check` run on it once to test whether Copilot reviews in a temporary fork. Acceptance: the owner has seen the summary line and the records' permissions; Copilot's result recorded in `fork-pr.md` (works, with its path enabled; or doesn't, with the substitute kept); `walk_throughs_spec` written from the run.

### Later: `/advisory-release`

Designed after `/advisory` has run live once, from the Release integration section above and what that run teaches, with the merge and publish mechanics GitHub documents tried on a throwaway advisory first.
