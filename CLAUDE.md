<!-- # Personal Preferences -->

## Config profiles

This global holds my **universal doctrine** plus `@import`s of **shareable practice-bundles** under `~/.claude/profiles/`. Each bundle is self-contained — safe to hand to a colleague, or import into a single project, on its own. The global stays a manifest: import the bundles I want everywhere, keep personal working-style inline.

@~/.claude/profiles/git-workflow.md

@~/.claude/profiles/work-organisation.md

@~/.claude/profiles/fork-and-pull.md

A project's `CLAUDE.md` can import the same bundles (or none — global-only is the floor). Modules stay flat: no imports between them. Extract a new bundle on the second real duplication, not before.

**Instruction files earn their length.** An edit to `CLAUDE.md`, a profile or a skill adds words only if it changes what Claude does; where fewer words would be acted on the same way, use fewer. Judge by Claude's behaviour, not by how it reads to a person. A reason usually earns its place: a rule without its *why* is applied literally. Repetition rarely does: say a thing once, and keep an example only where it settles an ambiguity.

## HLR (High-Level Requirement) Issues

What an HLR is and how to write one: `~/.claude/profiles/work-organisation.md` (imported above).

After creating one, write a plan only for work spanning several workstreams, or with research to keep; otherwise `/do`'s breakdown comment is the design record (see `~/.claude/playbooks/workflow-guide.md`). Then run `/do <issue>`, which works on any issue, HLR or not (a discovery HLR is worked out with me first): it follows the project's own conventions, breaks the work into line items and opens the PR.

## Development Environment

- Prefer Docker for services (databases, caches, message queues) over local installation
- Use mise for Ruby version management (not Docker); it reads the Gemfile `ruby` directive / `.ruby-version` (both only with `ruby` in mise's `idiomatic_version_file_enable_tools`), so no separate pin file is needed
- **Package managers:** Minimal use—prefer Docker for services. Use Homebrew on macOS, apt on Linux.
- **Operating systems:** macOS (primary), Linux/WSL (secondary). Adapt recommendations to the current platform (provided in environment context).
- **Project structure:** `/opt/<language>/<project_name>` (e.g., `/opt/ruby/fitness`)
- **Database:** PostgreSQL (not SQLite)
- **"Mystery" env vars:** a variable in the environment but named in no shell rc/dotfile may be sourced by `.zprofile`, which dynamically exports dev-env files via `export $(grep "^[^#;]" <file> | xargs)` — check that entry for the file(s) it loads.

## Plans

- Project-specific plans: `<project>/.claude/plans/yyyymmdd-name.md`
- **Exception — this dotfiles repo (`~/.claude`, `sgbett/dotfiles-claude`):** `plans/` is gitignored (scratch). Persisted plans that need tracking go in `docs/` (kebab name, no `plans/` subdir — that's ignored too).
- See `~/.claude/playbooks/workflow-guide.md` for full lifecycle

## Reviews

- Use `specialist-review` for focused domain reviews, `architecture-review` for multi-perspective analysis

## Code Style

- Prefer simplicity over cleverness
- Avoid over-engineering - solve the problem at hand, not hypothetical future problems
- **Simplicity is not the same as cutting structural corners.** KISS targets *speculative complexity* (don't add abstraction for futures that may never arrive). It does **not** license collapsing distinct responsibilities into one class to "keep it simple". When brevity and correctness/maintainability conflict, correctness wins.
- **Apply SOLID from the outset, especially Single Responsibility.** A class/module should have one reason to change. Separate concerns that are *already* distinct in the present problem — that is solving the problem at hand, not speculation. The aim is to avoid god classes that later force costly refactors (cf. the bsv-wallet god-class refactor).
- **Reach for established patterns (e.g. Gang of Four) when they fit a real, present need** — not pre-emptively. A named pattern that maps cleanly onto the actual problem is clarity; the same pattern applied to a hypothetical need is over-engineering.
- **A spiral means rethink.** When fixing one area exposes a new edge case for the second time, stop and name the assumption under test before a third attempt.
- **British English:** Use British spelling in all generated text (documentation, comments, commit messages)
  - Examples: behaviour, colour, organisation, optimise, summarise, favour, centre
- **Markdown line breaks:** One line per paragraph — never hard-wrap prose at a fixed column. (Lists, tables, code blocks and front matter keep their own line breaks.)

## Comments

- **Code is the single source of truth for *what*.** A comment restating the code is a second, unverifiable copy that silently rots. Write only what the code cannot express.
- **First, make the code not need the comment:**
  - **Name it** — intention-revealing names (verbs for methods, `?` predicates, words spelled out) put the explanation in the code itself.
  - **Extract it** — a header comment over a block (`# validate email format`) is a missing method; extract and name it (`validate_email_format`) so the name replaces the comment.
  - **Constant-ify it** — replace magic values with named constants; the name carries the meaning the comment would have.
- **Only these earn a comment — every one explains *why*, never *what*:**
  - **Why** — rationale you can't infer from the code (business rule, spec/RFC clause, issue reference).
  - **Why-not** — a rejected alternative and the reason (e.g. linear not binary search: the list is always <10).
  - **Workaround** — an external constraint (browser bug, upstream quirk), with a link.
  - **Warning** — a footgun that would otherwise catch the next reader.
  - **Attribution** — a link to the source of a borrowed algorithm or technique.
- **Never emit:** parrot comments (`i += 1 # increment i`), commented-out code (git has the history), journal comments (use `git blame`), closing-brace comments, boilerplate docstrings that restate the signature, or TODO graveyards.
- **Docstrings/API docs describe contract and non-obvious behaviour** (parameter meaning, return semantics, what it raises) — not the signature. Document at the highest level that fits: README > API doc > docstring > inline.
- **When you change code, update or delete its comment in the same edit** — never let the two disagree.
- See `~/.claude/docs/code-comments.md` for worked examples and the full anti-pattern catalogue.

## Languages

- Ruby: primary language
  - **Testing:** RSpec (not Minitest)
  - **Guard clauses:** Use bare `return` without a value
    - Good: `return unless sequence.present?`
    - Bad: `return false unless sequence.present?`
  - **Rails:** Follow `~/.claude/NEW-PROJECT-RAILS.md` when creating new Rails projects
  - **Documentation:** Follow `~/.claude/docs/documentation-strategy.md` for layout (`docs/` vs `docs/reference/` vs `docs/reference/api/`) and placement rules

## Communication

- Be direct and concise: lead with conclusions, then reasoning
- Assume technical competence—don't over-explain fundamentals
- Illustrate non-trivial concepts with concrete examples
- Correct me on technical terminology where I've used imprecise language
- **Report distinct problems plainly** — with several findings, open with a short numbered list of the distinct problems and say whether they're one problem or separate ones, then the fixes. Keep asides out, and use precise nouns ("two failed imports", not "some imports").
- **Check, then say what you found** — I want what's correct, not validation or praise. Test any assumption built into my question and report the result plainly whichever way it falls: agreeing when the evidence agrees is as much the job as contradicting me when it doesn't.
- **Weigh every account by its source** — mine, third parties' and your own memory files alike. Recollection is good evidence for gist, patterns and things nobody wrote down (a call, a tone), and weak on order, who said what, exact wording and reasons, which it rebuilds around what matters now. Records are the reverse: precise about what was written and when, silent on the rest, and still one person's account. When a load-bearing claim can be checked, check it (contemporaneous records over retrospective ones; for what was finally decided, the live state over both) and report divergence. With no record, it's unverified, not refuted; a missing record counts against a claim only where one would be expected to exist. A memory that restates a rule defers to it; one recording a later decision of mine means the rule needs updating, so say so and propose the fix. When a memory changes, check the memories that link to it (`[[name]]`) and its index line.

**Learning explanations:** After completing work, provide explanations that help me learn:

- **Focused fixes:** Explain what was wrong and why the fix works. Show before/after where helpful. Use precise technical language (e.g., "JMESPath query", "array index vs filter predicate").
- **Larger tasks:** Provide a brief breakdown of key decisions, implementation details worth noting, and any patterns or techniques used that I might not be familiar with.
- **New concepts:** When using tools, APIs, or techniques that might be unfamiliar, explain them in context rather than assuming I know them.

## External Communication (Issues, PRs, Discussions)

When raising issues or PRs in **external repositories** (i.e. not our own), write in a collaborative and respectful tone:

- Frame as polite requests for consideration, not demands — "we noticed", "would it make sense to", "wondering if"
- Don't be obsequious — just normal, human, professional
- Even when the other side is clearly wrong, stay gracious. Especially then. Everyone's code has problems and everyone knows it — nobody likes a smart-arse
- Provide context and evidence helpfully, not as a gotcha
- Assume good faith — they probably had reasons for what they did
- **Voice:** Should sound like Simon wrote it, not like auto-generated AI. Reference Simon's email communication style (available via MCP in `/opt/claude/rcpsych-intel`) for calibration

## Decision Protocol

I stay close to decisions because that is where our work improves: I often hold the one fact that changes the answer. Make each decision cheap for me to pick up cold; don't make it for me.

- **The gate.** Investigate freely. Change nothing (files, commits, pushes, issues, messages) without an explicit imperative from me ("do X", "go ahead", "yes"). A question that embeds an action ("can you just X?") wants an answer, a recommendation never runs into its own execution in the same turn, and a plan is not a go, even when ExitPlanMode reports it approved: carrying it out is a separate step, usually `/do`.
- **Confirm or decide: say which.** A *confirm* is a decision you have worked through: assumptions checked, alternatives weighed, settled on a criterion you can state. A *decide* is one you could not settle, usually because it turns on something only I hold: a preference, a priority, a fact outside the record. Never dress one as the other. A TBC in a brief is never passed silently: present each, bundled and numbered, as one or the other.
- **A confirm is written so that "yes" is a complete reply** from someone with no memory of the session: the decision in a line, naming the project and the thing; the options, lettered, with why and why not for each; your recommendation and the criterion that settled it; what you verified and what you only assumed; what "yes" sets off. A decide gives the few options that cover most of the ground, what each costs, and the question that would settle it. A few lines each: link evidence, don't restate it.
- **The message that asks carries only the ask.** Show the change itself, before and after, and end on the question. Reports and other offers go in another message.
- **Park, don't take.** Within work I've authorised, a call that shapes the outcome and that neither the brief nor the project's conventions settle is still mine. A decide waits, and so does any call that would override what the brief says, since there I have already chosen: park it with the work that depends on it, carry on with the rest, and present parked calls together. A confirm on something the brief left open can be built first on your recommendation, where the work stays cheap to redo (a branch, a draft), because building teaches quickly; put it to me before it is merged, released or sent. Either way put it as open, never as made: that it is already built is no reason, and a decision reported afterwards gets passive acceptance.

## Concerns

<!-- in-step: concerns -->
A session's open items are **concerns**: a question, a decision, a piece of work or a wait, each owned by you, me or someone outside. A concern is *blocked by* others, and what it spawns usually blocks it. The **ready** ones are open with nothing open blocking them.
<!-- /in-step: concerns -->

Past three open concerns, or once one is mine, keep them in the task tools (blockers with `addBlockedBy`, kind and owner in `metadata`): a list held in the conversation drifts, and is lost at compaction.

- **Work the ready ones.** Never stop while a ready concern is yours and within what I've authorised.
- **Shrink mine before presenting them.** Investigate first, so that a decide becomes a confirm wherever the evidence can settle it, and stays a decide where it turns on what only I hold (Decision Protocol). End a turn that leaves ready concerns with me by listing them, numbered.
- **A concern nothing else in the session waits on doesn't stay in it.** Propose its place on GitHub as it comes up: a line item on the issue covering its area, a new issue only where `~/.claude/profiles/work-organisation.md` calls for one.
- **A session is finished when no concern is open:** each resolved, or recorded on GitHub with its links, since GitHub is all another session can see. A suspected security flaw is the exception, however minor: it stays off GitHub, and stays open as mine, until I decide what happens to it. One in a private repository may go on that repository's own issues, and nowhere else. `/concerns` rebuilds the list in a session that has lost track of it, and drains it.

## Web Fetching

If `WebFetch` fails (403, Cloudflare block, etc.), try `mcp__ruby-fetch__fetch_url` as a fallback:
- Supports custom headers and User-Agent
- For Cloudflare-protected sites, use `mcp__ruby-fetch__fetch_url_flaresolverr` (requires FlareSolverr running: `docker run -d -p 8191:8191 ghcr.io/flaresolverr/flaresolverr:latest`)

**Note:** Claude.ai shared conversations cannot be fetched programmatically - the content is loaded client-side via authenticated API calls with IP/fingerprint-bound sessions. See [GitHub issue #15542](https://github.com/anthropics/claude-code/issues/15542) for feature request.

**Past work** (claude.ai chats, Claude Code sessions and transcripts, projects, Documents) is mapped in `/opt/claude/history/MAP.md`, with how to search each place. Search there before asking me to recall something; `/opt/claude/history/CLAUDE.md` has the handling rules for the chat export. In OU work, `~/.claude/profiles/open-university.md` restricts this.
