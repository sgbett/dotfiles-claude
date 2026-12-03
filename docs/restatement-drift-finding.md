# Documents that restate each other: finding

The result of the discovery in #40: a census of restatements across this setup, a survey of how others handle drift between documents, and the owner's decisions. Adoption is tracked in #53.

Taken 29 November to 1 December 2026. The census read private repositories and memory files, so their cases are described here without names; the per-finding data is held locally.

## The question

Documents restate each other, and seldom word for word: one expands on another, summarises it, or illustrates it with an example. Restating is part of how prose explains, so the aim can't be to remove it. The trouble comes when one side changes and the other doesn't. #40 asked whether that hurts here, whether it's a known problem with answers to adopt, and whether it needs a mechanism or a rule would do.

In scope: the documents around the development (issues, plans, ADRs, profiles, rules, skills, memories, and the copies vendored from this repository) and whether they agree with each other. Out of scope: whether documentation still matches the code.

## Census

### How it was taken

Eight readers, one per area and two on memories, each listed the restatements it found and judged each one consistent, drifted, contradictory or unclear. A second agent per area re-read every claim that wasn't consistent and tried to refute it. A ninth mapped what the existing checks cover. Everything was read-only; 621 files were read.

| Area | What it compared |
|---|---|
| Core | This repository's core documents with each other: `CLAUDE.md`, profiles, workflow guide, READMEs |
| Skills | Skills, agents and commands against the rules and each other |
| Records | `docs/` plans and reviews against the live rules |
| Vendored | Profile copies in other repositories, and each repository's own restating of the global rules |
| Memories | Twelve projects' memory directories: index lines against files, memories against the rules they restate, memories against each other |
| Issues | This repository's issue text against the files it describes |
| Application | One large private repository's own instruction documents with each other |

### Numbers

862 restatements were counted: 644 consistent and 218 not. Readers listed 219 as not consistent; verification confirmed 191, found 27 real but overstated, and 1 wrong. Of the 218: 127 drifted (one side moved on), 41 contradictory, 50 unclear (the reader couldn't tell which side is right). 181 are between passages meant to be current; 37 involve a dated record.

Two cautions. Some drift is counted twice, because the areas overlap: seven vendored findings are seven passages of one file that is four commits behind its source. And agreements are under-counted, since a reader notices a difference more readily than an agreement. So a quarter is an upper bound on the drift rate, not an estimate.

### Where, and what kind

By area: memories 76, the application repository 35, skills 27, vendored 27, issues 26, records 16, core 11.

| Kind | Not consistent | Consistent |
|---|---|---|
| The same fact in different words | 112 | 275 |
| Summaries and index lines | 53 | 312 |
| Examples | 19 | 12 |
| Exact copies | 16 | 21 |
| Expansions | 4 | 23 |
| Other | 14 | 1 |

- **Reworded facts are half of all the drift.**
- **Of the named kinds, examples drift at the highest rate** (19 of 31). Five now contradict the rule they illustrate: a sample command using a retired tool, an example issue title without the required prefix.
- **Summaries mostly hold.** Every memory index line was paired with its file: of 270, at most 16 no longer say what their file says.
- **Exact copies are four cases.** 13 of the 16 findings are one vendored file behind its source, seen from five areas.

### How long

Of 180 findings that could be dated, 92 began in November 2026; the oldest date from January. Drift comes in bursts after a rule changes: by a rough keyword count, about 45 trace to this November's rework of the git rules, 10 to retired commands, and 7 to the move from rvm to mise in August. One rule change leaves many stale restatements behind it.

### What it cost

18 findings point to any evidence of cost, and in most the evidence is the cost of the original incident, not of the stale text. Three cases where stale or conflicting text plausibly led to a wrong action:

- `/do`'s ban on force-pushing outranked a project's rule to rebase, while the git profile said nothing on keeping a branch current; a session merged the base into two branches by hand, unannounced, citing "the git-workflow rules and `/do`" (`docs/git-strategy-review.md`).
- A premise restated from a review into an issue is the stated reason a hook was built, fixed twice and then removed (#41's own account).
- A memory recording a temporary constraint was still read as current, and a session proposed a slower route on the strength of it, which the owner overruled.

A missing record is weak evidence, since nobody routinely writes down that a stale document caused something. But the census found far more drift than recorded harm.

### Distinctions that came out of the reading

- **Live against record.** A dated plan that differs from today's rule isn't drift unless something still reads it as current, such as an open issue body or a live document that points at it as guidance.
- **Contradiction against lag.** 37 findings are live passages that now tell the reader to do opposite things, such as `CLAUDE.md` saying mise while sending the reader to a guide whose steps use rvm. These are the ones an agent could act on wrongly.
- **Index lines loaded every session.** A memory index line is short, but it is what an agent reads first, and one gave a command pattern its own memory file says not to use.

### Could it be a link?

A third each: 72 could be a link with no loss, 73 partly, 73 not. Reworded facts are where a link would do most (48 yes, 44 partly, 20 no). Summaries, vendored copies and examples mostly do a job a link can't: a summary is there to be scanned, a vendored copy has to work where its source isn't loaded, and an example has to sit beside what it illustrates.

### What `/repo-consistency` covers

Eight checks written as prose for a model to follow, one script (`git-settings audit`) and a set of specs, all run on demand; nothing runs at commit, push or merge. The deterministic parts catch one vendored file against its source (that it differs, not where), the tier line, and the skill list in code. Nothing covers memory files, issue text, reworded facts by any deterministic means, examples against their rule, `profiles/` as documents, or copies beyond the one vendored rules file. A check existing hasn't stopped the drift it checks for: `SKILLS.md` against the skills is one of the eight, and `SKILLS.md` has had no entry for `/do` since October.

### Not covered

Six smaller memory directories, and repositories with no memory or rules files; issue text in other repositories; pull request descriptions and review comments.

## Survey

How others handle it, checked against the full text of every paper and page cited.

### Is it a known problem?

**Documentation drift is old and well studied, but almost all of it is documentation against code.**

- Aghajani et al., [*Software Documentation Issues Unveiled*](https://emadpres.github.io/pdfs/icse2019.pdf) (ICSE 2019), built a taxonomy of 162 documentation issue types from 824 artefacts. Up-to-dateness (190) is one of three content subcategories and the second-largest category overall. Drift between documents appears only as uncounted leaves: outdated translations, links to an old version of a document, and cloned documentation that was hard to maintain.
- Tan, Wagner and Treude, [*Detecting Outdated Code Element References in Software Repository Documentation*](https://arxiv.org/abs/2212.01479) (EMSE 2023): 28.9% (265 of 918) of the most-starred GitHub projects' READMEs and wikis name a code element since deleted everywhere; 82.3% did at some point in their history.
- Panthaplackel et al., [*Deep Just-In-Time Inconsistency Detection Between Comments and Source Code*](https://arxiv.org/abs/2010.01625) (AAAI 2021): checking a comment when its code changes beats checking after the fact: like for like, about 83 against 65 F1 on a cleaned sample, 78 against 67 on the full test set.

None of these papers' related work covers drift between prose documents.

**Drift between documents is the technical writer's problem, and their answer is reuse by reference, not detection.** DITA's [content reference](https://docs.oasis-open.org/dita/v1.2/os/spec/archSpec/conref.html) renders one fragment wherever it's referenced. Lori Fisher ([IBM, 2003](https://faculty.washington.edu/farkas/TC510-Fall2011/FisherSingleSourcingReuse.pdf)) argues that information "updated from a single source is more likely to be accurate—as well as cheaper to maintain", and warns that information "designed for one context and force-fit into another" reads awkwardly. Keith Schengili-Roberts ([Lavacon 2016](https://www.ditawriter.com/wp-content/uploads/2026/03/DITA_Reuse_Presentation_Lavacon_Final.pdf)): "don't conref below the level of a phrase", since past some point the reference costs more than the writing.

### Is the agent angle new?

**On cost, yes in kind, small in measured size; on volume, no evidence either way.** Both studies are instruction file against code; applying them to document against document is an inference, except for one case.

- Xu and Wu, [*Stale Instruction Files Override the Code in Coding Agents*](https://arxiv.org/abs/2610.30571) (October 2026): 40 small synthetic Python projects whose instruction file asks for one coding convention while the code uses another; Claude Code and Codex CLI, 320 runs. 90.1% of choices followed the stale file. Claude Code named the conflict in 79 of 80 runs, and in those runs 86.2% of its choices still followed the file. One sentence in the user-level instruction file, giving the existing code precedence and asking the agent to point out each inconsistency, moved choices following the code from 4.2% to 91.4%. It is the only intervention tested, and there was no condition where the file was right and the code stale, so its downside is unmeasured.
- Mehtiyev et al., [*When Instruction Files Go Stale*](https://arxiv.org/abs/2611.09802) (November 2026): three real stale lines, 22 bug-fix tasks, 732 runs of Claude Haiku and Sonnet. A stale line mattered only when the task led to it: it was followed in 78 of 80 runs where it named a test command, and 55 of 80 where it named a procedure. **In one case a second instruction file in the repository already gave the correct location, and agents still followed the stale `CLAUDE.md` in 55 of 80 runs**: the one direct case of drift between documents. The measured cost was small and uncertain (about two extra tool calls, for one model, not significant after correction), but partly invisible: a stale test command ran no tests, agents piped it through `tail` and read the output as a pass, and none flagged it. Correcting a stale line removed all its effect; deleting it removed most of the effect and none of the extra effort. No instruction file was edited in any run, and none of 133 encounters proposed a fix, though the tasks asked for code fixes, not upkeep.
- [Claude Code's documentation](https://code.claude.com/docs/en/claude-md): "if two instructions contradict each other, Claude may pick one arbitrarily."
- Research on agent memory ([STALE](https://arxiv.org/abs/2605.06527), [Memanto](https://arxiv.org/abs/2604.22085), [TEPA](https://arxiv.org/abs/2608.07429), [MemoryAgentBench](https://arxiv.org/abs/2507.05257)): replacing a memory under the same key is effectively solved; carrying a change through to memories that depend on it is not. Models also accept a stale premise in the user's own question. None of these studies memory kept as files, so applying them here is an inference.

So the issue's first point holds: an agent carries out a stale instruction it has noticed, and follows the stale one of two files. The cost per incident is small, recurring and partly invisible, which fits the census.

### What others do

Against the mechanisms parked on #40:

- **Link, don't restate.** Content references; one `AGENTS.md` with a short `CLAUDE.md` deferring to it; Claude Code's `@` imports. The reuse literature adds its limits: not below a phrase, and not where the contexts differ.
- **Copy text in from a source.** [cog](https://nedbatchelder.com/code/cog/) (since 2004) hides generator code in comments and has a `--check` mode for CI; markdown-magic and embedme do the same for Markdown. Agent-rule sync tools generate each agent's file from one source, which solves a problem this setup doesn't have.
- **Declare consistency and check it, deterministically.** Google's IfThisThenThat lint: `LINT.IfChange` … `LINT.ThenChange(path)` marks a pair, a change to one side without the other raises a finding, and a reason in the commit message bypasses it. In [Fuchsia](https://fuchsia.dev/fuchsia-src/development/source_code/presubmit_checks) a finding blocks submission, and Markdown is supported through HTML comments. Google's linter is internal; [slnc/ifchange](https://github.com/slnc/ifchange) is an open-source version that handles Markdown and ships a pre-commit hook, but is pre-1.0. Neither open-source version can name a target in another repository.
- **Declare consistency and check it, by a model.** Claude Code's `/doctor prompt-audit` looks for instructions written for older models, references to files or commands that don't exist, and files that contradict each other, and only proposes edits. By default it reads `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md` and the rules, skills, commands, subagents and output styles under `.claude/` and `~/.claude/`; it isn't documented to follow `@` imports or read memories, so by default the census's largest area is out. It accepts a path, so the memory directory can probably be passed explicitly (untested). *Superseded by [the audit test on #53](https://github.com/sgbett/dotfiles-claude/issues/53#issuecomment-7347336026): in practice the default scope follows `CLAUDE.md`'s `@` imports, and a memory directory passed by path is audited.*
- **Structured source, rendered into each document.** Nothing suggests it at this scale.

Two established practices, not in the parked table, settle which side to believe instead of keeping both consistent:

- **Precedence.** Xu and Wu's sentence is the one intervention there with a measured effect, measured only for a file against code. Whether a precedence rule between documents works the same way is untested.
- **Superseding records.** An accepted ADR is immutable and a changed decision gets a new record ([Fowler](https://martinfowler.com/bliki/ArchitectureDecisionRecord.html), [AWS](https://docs.aws.amazon.com/prescriptive-guidance/latest/architectural-decision-records/adr-process.html)). Fowler marks the old one superseded with a link to its replacement; AWS records the history in the new record instead; [GDS](https://gds-way.digital.cabinet-office.gov.uk/standards/architecture-decisions.html) also allows edits for clarifications. This is the census's "live against record" distinction, settled practice in its core.

### On the parked hypotheses

- "Drift hurts most where the same fact appears in different words": holds on volume, unshown on harm.
- The staging (link first, then a reminder, then copying text in): copying in has four cases to work on. The light check has a deterministic form in IfChange, proven at Google. Precedence, absent from the staging, is the one step with any measured effect, though measured only for a file against code.

### Gaps

Nothing found on drift between issue text and files, or between a profile and its vendored copies beyond generic sync tools. Not read: leads on documentation debt (Rios et al. 2020; Uddin and Robillard 2015), prose linters such as Vale, and Danger-style "if X changes, Y must" rules.

## Decisions

The owner's, on 1 December 2026:

- **Aim:** rules, an on-demand audit, and a checked marker on a few pairs. Drift is common and recorded harm thin, but agents follow the stale side of a conflict, even one they have noticed, and never repair it unprompted. So the answer relies mostly on conventions, checks on demand, and enforces only where a pair is known to drift and matter.
- **Documents covered:** instruction files (`CLAUDE.md`, rules, profiles, skills, agents, commands, and copies vendored from this repository), memory files, `docs/`, plans and ADRs, and GitHub issue and PR text.
- **Portability:** what goes in the profiles works for a collaborator without Claude; elsewhere it may rely on Claude Code.
- **Ceremony:** markers on a few pairs only, checked by a pre-commit hook. No marker anywhere else.

## Recommendation

The rules are now stated in [`profiles/work-organisation.md`](../profiles/work-organisation.md#documents-that-restate-each-other) and, for memories, in the global [`CLAUDE.md`](../CLAUDE.md) under "Weigh every account by its source": those two are the live statement; this section records the recommendation as made.

1. **Rules.** Say which side wins: the live rule over a dated record, a source over its copy, a rules file over a memory. Supersede a dated record rather than rewrite it: mark it and link to what replaced it. When a rule changes, find and fix its restatements in the same change, since drift comes in bursts after rule changes. Correct a stale restatement rather than delete it, unless a link takes its place. Link rather than restate where a link serves the reader.
2. **On-demand audit.** Test `/doctor prompt-audit` against the census findings, with the memory directory and the profiles passed by path, and record what it catches. Run it, or whatever replaces it, after a rule changes. *Superseded by [the audit test on #53](https://github.com/sgbett/dotfiles-claude/issues/53#issuecomment-7347336026): it wasn't stable enough to adopt as the check after a rule changes.*
3. **Markers on a few pairs.** IfChange-style markers on the few pairs, within one repository, that the census found drifted and that an agent acts on, checked at commit by a pre-commit hook. Which pairs, and which tool (`slnc/ifchange` is pre-1.0), is the follow-up's to settle. A hook can't reach copies in other repositories, issue text, or files outside git: those stay with the rules and the audit.

#53 carries all three.
