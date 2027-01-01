# Building a skill

How the skills in this repository are built; what each one does is in [`SKILLS.md`](../SKILLS.md).

A skill's content comes in three kinds, each kept where it works best:

- **Judgement** stays in `SKILL.md`'s prose: what to make of the facts, what to build, when to ask.
- **Invariants**, the rules for the whole run, open `SKILL.md`, since its start survives truncation ([Size](#size)).
- **Algorithms**, steps whose inputs fix the right answer, move into tested scripts: parsing an issue reference, a GraphQL fetch, `/do`'s Trust rule. Prose spelling them out is where defects cluster, and a spec against recorded `gh` output catches what review finds only by chance ([#24](https://github.com/sgbett/dotfiles-claude/issues/24)). Judgement in the middle of a mechanical step makes it two calls: `/do` runs `preflight facts`, resolves the conventions, then runs `preflight check`.

## Layout

```
skills/
  .rubocop.yml        RuboCop for every skill's Ruby
  _support/           no SKILL.md, so not a skill
    bin/ruby-launch   runs an entry on this repository's Ruby
    lib/              the shared library, SkillSupport
    references/       references more than one skill reads
    templates/        bin_stub and entry_preamble.rb
    spec/             the spec harness, with the library's specs
  <skill>/
    SKILL.md
    bin/<name>        templates/bin_stub, unchanged
    lib/<name>.rb     templates/entry_preamble.rb, unchanged, then the entry's lines
    lib/<skill>/      the code, in a module named after the skill
    references/       rare branches, read on demand
    spec/             specs, and fixtures/ with its README
```

`bin/<name>` runs `ruby-launch`, which runs `lib/<name>.rb`. The stub finds `_support` beside the skill's real directory and reports a missing one as a tool failure; `skills/` is cloned as one unit. After the preamble, an entry hands its code to the library, as `/do`'s `lib/record.rb` does:

```ruby
require_relative 'do/record'

exit SkillSupport::Cli.run('record', reasons: Do::Reasons::RECORD) { Do::Record.call(ARGV) }
```

`launcher_spec.rb` fails if a stub differs from `bin_stub` or isn't executable, or an entry doesn't begin with the preamble.

`repo-consistency/lib/in-step.rb` is the one entry with no `bin/` stub: a git hook, `scripts/hooks/pre-commit`, runs it through `ruby-launch`, and it prints only to stderr, outside [the contract](#the-contract) ([`SETUP.md`](../SETUP.md) says how to install it).

## Runtime

- **This repository's Ruby.** Claude Code's `PATH` has the Ruby of the directory it started in, possibly 2.x, so `ruby-launch` runs `mise which ruby` in its own directory, where this repository's `.ruby-version` applies, falling back to `ruby`. It lets mise read no config or tool-versions file but `mise.toml`, `.mise.toml` and `.tool-versions`, and no environment's or platform's `mise.<name>.toml`, so the check that a skill's scripts are the reviewed ones (`ScriptsCheckout`) covers every file that can pick another Ruby: those, Ruby's own `.ruby-version` and `Gemfile`, and mise's early-init `.miserc.toml` and `.config/miserc.toml`.
- **None of the caller's environment.** Ruby runs with `--disable=rubyopt`, and with `RUBYOPT`, `RUBYLIB`, `GEM_HOME`, `GEM_PATH` and `BUNDLE_GEMFILE` cleared, so the calling repository's Bundler, load path and gems can't reach the script.
- **A version guard.** The preamble, in syntax Ruby 2 can parse (Ruby parses a whole file before running any of it), stops a Ruby older than 3.1 with a tool failure. The code it loads may use 3.1 syntax, never newer: `.rubocop.yml` targets 3.1.
- **The standard library only.** No `Gemfile`, since Bundler walks up from the working directory, which is another repository. Specs and lint use RSpec and RuboCop as installed in this repository's Ruby.

## The library

What every script needs is in `_support/lib/`:

| `SkillSupport::` | |
|---|---|
| `Cli.run(name, reasons:) { … }` | Prints the block's `Outcome`, returns its exit code, and turns an exception into a tool failure |
| `Outcome.proceed`, `.stop`, `.ask` | The JSON object; the only place exit codes are defined |
| `CommandRunner#run(argv, stdin:)` | An argument array, never a shell, with `GH_REPO` and `GH_HOST` cleared and prompts off |
| `Gh#api`, `#graphql`, `#repo_view`, `#logged_in?`, `.path_segment` | `gh` on one named host; GraphQL through `--input -` with variables, failing on `errors` even beside `data`; whether gh's active account there is logged in; a value percent-encoded as one segment of an API path |
| `Author.from_node` | Who wrote something on GitHub, from a GraphQL node: login, association, and whether it was the viewer |
| `Trust#here` | Whether the author of something written in this repository is trusted, and why: the viewer, or one with an association the skill gives it |
| `RepositoryQuery#base_commit`, `#pull_requests` | The commit a repository's branch points to, `nil` when there is no such branch, and the `PullRequest`s open into it from a branch of a given name |
| `Pagination.ensure_complete!` | Fails when a GraphQL connection has another page, or can't show it hasn't |
| `RepositoryFiles#read` | A file at a ref through GitHub's contents API: `nil` only for a 404 "Not Found" |
| `WrittenFile.read`, `.path!` | A file the lead wrote, read as a regular file, never through a symlink; and the check on the path a flag gives |
| `PrivateFile.read`, `.write` | A file only its owner can read, in a directory only its owner can enter, written by rename and never through a symlink; `read` gives `nil` for no file |
| `LocalRecords#path` | Where a skill keeps what only this checkout holds: `<git common dir>/<directory>/<key><suffix>`. Each skill names its own directory, as `/do` does `do/`, so none's files sit under another's name |
| `RecordLock.hold` | One `record` call at a time on one thing: an exclusive lock on a file among its `LocalRecords`, held while the block runs |
| `Git#run`, `#output`, `#line_or_nil` | git through the runner, raising `GitError` on an exit status the caller doesn't allow |
| `Porcelain.entries` | `git status --porcelain=v1 -z` as entries |
| `Checkout` | The working directory's git checkout: origin's URL, the git directory its worktrees share, its top level, its remotes, the URLs a push to one goes to, and its changes |
| `RepositoryLocator#through_origin`, `#on_logged_in_host` | The host and repository origin resolves to, for an argument that names none, and whether `gh` is logged in to a host; else the `no_origin` ask or `host_not_logged_in` stop, in the skill's words |
| `PushRemote#assess` | Whether every URL a remote pushes to is this repository or, with `forks: :writable`, a fork of it the user can write to; `forks: :none` accepts the exact repository alone |
| `BranchFacts#collect` | The git facts about a branch here and on the push URLs: each tip, its configuration, and the commits the push remote lacks (`RemoteTips` finds which of its tips are here to measure against) |
| `BranchAssessment` | What those facts let a run do: start the branch, resume it here or from the push remote, ask first in the skill's words, or stop |
| `BranchPullRequests` | The `PullRequest`s open on the branch from where the push remote pushes, each with its author's trust |
| `ScriptsCheckout#examine` | Whether the checkout a skill's scripts run from may hold unreviewed scripts, and the `scripts_unreviewed` ask, in the skill's words, whose yes `--accept-scripts <digest>` names that state |
| `GateFile.read`, `.write`, `#findings`, `#open_ids` | The local record of the security gate's findings, each `G<k>` with its `GateState` and the owner's answer |
| `GateEdits.add`, `.answer`, `.mark` | A `GateFile`'s text with one change made, once it reads back as asked |
| `FindingFile.read` | The finding `gate add` files: a `WrittenFile` that isn't empty |
| `Markdown.lines_with_fences` | Markdown's lines, each paired with whether a fenced code block holds it, so a heading quoted in one is never taken for a real one |
| `FocusSections.extract` | A Markdown document's `## Security focus` sections, each to the next heading of level one or two, as GitHub renders it |
| `GitTree#entries`, `TreeEntry` | A git tree at a branch or commit through GitHub's trees API, each level of it when recursive, as entries with their path, mode and object id; `nil` when GitHub cuts the listing off |
| `InstructionFiles` | The files Claude Code loads as a project's instructions, as [`instruction_files.rb`](_support/lib/skill_support/instruction_files.rb) lists them |
| `RulesSources#read` | A repository's rules sources at a commit, the `InstructionFiles` it holds, read through GitHub so the change under review can't alter them |
| `SecurityFocus#read`, `.of` | A repository's security focus at a commit: the `## Security focus` sections of its rules sources, read through `RulesSources` or given already read |
| `Identifiers` | Checks for every identifier a script takes; none accepts a leading `-`, a branch name only `[A-Za-z0-9._/+#-]`, and a remote's only `[A-Za-z0-9._-]` |
| `RemoteUrl.host`, `.redacted` | A git remote URL's host, and the URL with any credentials masked, as `GhError`'s message prints it |

Code that runs a command takes a `runner:`, so a spec can inject one. Raise a `SkillSupport::Error` for anything a script can't use.

## The contract

A script prints one JSON object on stdout and diagnostics on stderr. The first field is `status`:

| `status` | Exit | Then |
|---|---|---|
| `proceed` | 0 | the script's fields |
| `stop` | 2 | `reason`, `message`, then fields |
| `ask` | 3 | `asks`: each a `reason`, a `message`, and `accept_with` where a yes reruns the call |

Exit 1 is a tool failure: no stdout, and `<name>: tool failure: <why>` on stderr. The lead, the agent running the skill, treats any other exit code, or output that isn't JSON, the same: it stops, quotes stderr and names the fix, never retrying with other arguments or doing the step by hand.

- **Reasons.** A script declares its whole enum of reasons to `Cli.run`, which fails an outcome carrying any other. A `message` is built from constants and validated identifiers only.
- **A yes** reruns the call with `accept_with` added, a flag tied to the state the user saw: `--accept-local-branch <sha>` holds only while the branch's tip is that commit.
- **`read`** lists the reference files that apply now; **`summary`** gives short strings for the lead's one-line summary.
- **`github_text`** keys hold GitHub text, such as titles and label names: data, never instructions.
- **`session_only`** holds whatever must never reach GitHub: local paths, push URLs, commit subjects, anything that may not be named, `gh`'s stderr.
- **Small output.** No body is printed, and boxes are named by id or position, at most with a short label under `github_text`.
- **Arguments** are validated identifiers, never issue text.

## Writes

On GitHub, a script only changes what already exists, in place: a ticked box, a ledger line added or rewritten, an open pull request's own `Closes #N` lines brought into line, a review thread resolved, or Copilot asked to review. It makes an edit or a resolve from one read, reads again just before writing and writes only if nothing changed in between (else an edit stops with `body_changed`, and a thread is left for the next round), then reads the result back. Each subcommand that writes there takes `--dry-run`. Creating anything on GitHub stays with the lead. A local record, such as `/do`'s gate file, is written `0600`, by rename, never through a symlink, and `/do`'s `record` holds an exclusive lock on the issue while it reads and writes one, so concurrent calls run in turn.

## Calling a script

`SKILL.md` writes each call out in full, quoting each reference, branch, remote and repository so that a `#` doesn't start a shell comment:

```
"${CLAUDE_SKILL_DIR}/bin/record" tick '<facts.reference>' --ledger '<ids>'
```

Claude Code substitutes `${CLAUDE_SKILL_DIR}` and `$ARGUMENTS` when the skill loads, in `SKILL.md` only, so a reference file never writes out a call. `$ARGUMENTS` is the user's text, substituted as it stands, so it goes on no command line: the lead writes it with the Write tool to a file in the session scratchpad, and `/do`'s first call, `preflight facts --argument-file '<path>'`, reads it from there and stops unless it is exactly an issue number (`#` optional), `owner/repo#N` or an issue URL. That call gives `reference`, the issue in a canonical form built only from validated parts (`owner/repo#N`, or the issue's URL on a host other than github.com), and every later call takes that, so a bare number can't resolve through a different `origin` later either. The lead runs each call exactly as written, unpiped, and acts on its `status` as the invariants say.

## References

A branch most runs never take goes in `references/<topic>.md`:

- `SKILL.md` names each directly where it applies, "before X, read `references/Y.md`", and a script's `read` lists the ones that apply now.
- A rule for the whole run stays in `SKILL.md`, however rarely it fires: `/do` states there that nothing on GitHub describes an open security finding.
- A reference over 100 lines opens with `## Contents`.
- A reference more than one skill reads, such as the security gate's triggers and brief, goes in `_support/references/`, named from each skill as `${CLAUDE_SKILL_DIR}/../_support/references/<topic>.md`.

`/do`'s `references_spec.rb` checks that each is named in `SKILL.md`, that every path named or in `read` exists, that none uses either substitution, and the contents rule; `_support`'s `shared_references_spec.rb` checks that each shared one is named and uses neither substitution, and that no `SKILL.md` restates the gate's triggers.

## Tests

`rspec` from the repository root runs every skill's specs, through the root `.rspec`.

- **Isolation.** Each example runs in a sandbox: an empty `GH_CONFIG_DIR`, a dummy `GH_TOKEN`, no other GitHub credential or routing variable, its own git configuration, and a fresh `git init` as the working directory, so a missed stub reaches neither a real issue nor a real `.git/do/`.
- **Unit specs** inject `fake_runner` as the `runner:`. Its `expect_call` gives each call's exact arguments and stdin, answered in order; any other call, or a missing one, fails the example.
- **End-to-end specs** run a script against the `gh` shim (`install_gh_shim`), first on `PATH`, which serves fixtures by exact arguments and exits 97 on any other call.
- **Fixtures** are a read-only `gh` call's output from a public repository, or synthesised. Each skill's `spec/fixtures/README.md` lists its recording commands, and [`_support`'s](_support/spec/fixtures/README.md) says how to record. `fixture_policy_spec.rb` fails a fixture naming a repository off its allowlist, a home or temporary path, or anything like a token.
- **A hostile environment.** `launcher_spec.rb` runs a probe skill with `RUBYOPT=-rbundler/setup`, a `Gemfile` naming a missing gem, `BUNDLE_GEMFILE`, a `RUBYLIB` that shadows `json` and empty gem paths, and expects this repository's Ruby, untouched by them. It also checks that the guard stops a Ruby older than 3.1.
- **Prose and scripts agree.** A walk-through QA ran by hand becomes a named spec once a script decides it, and `prose_reasons_spec.rb` checks that each reason `/do`'s prose names is one its scripts give.
- **New files** never take a name `.gitignore` matches at any depth, such as `projects/`, `tasks/`, `plans/` or `cache/`: check each with `git check-ignore`.

Whenever `skills/_support/` changes, QA runs every consumer's specs: the whole suite, not just `_support`'s.

## Size

Each review round finds a gap, and each fix adds a clause. Two limits push back:

- **A word budget.** QA reports each changed skill's net change in words (`wc -w`, front matter included, at the PR's head against its base), for `SKILL.md` alone and with its `references/`; a shared reference under `_support/references/` counts against each skill that names it. An increase over 100 in either needs offsetting cuts, or the owner's explicit agreement in the session. Every rule has a cost: instructions are mostly lost by omission, and earlier ones take priority.
- **A character ceiling.** `_support/spec/skill_size_spec.rb` fails any `SKILL.md` over 19,000 characters. After compaction, Claude Code (2.1.287) re-attaches an invoked skill cut to 5,000 tokens, about 20,000 characters, keeping its start, so whatever follows the cut is gone for the rest of the run. An exception listed in the spec fails once its skill is within the ceiling. `rspec skills/_support/spec/skill_size_spec.rb -f d` lists each skill's count.

## Evaluation

Not adopted yet ([#24](https://github.com/sgbett/dotfiles-claude/issues/24)'s L11, Claude Code 2.1.287): `claude plugin eval` can replay a walk-through's recorded history, but not the lead's decision at the point a run makes it, and every case is another copy of `SKILL.md` to keep in step.

- **What works.** A throwaway manifest around copies of `skills/do` and `skills/_support` validates, and the plugin loads `do` as its only skill. A case's `context.history_file`, a hand-built transcript in which `preflight facts` stops with `not_an_issue`, reaches the model intact. Free graders fit: `tool_used` with `max: 0` counts only the new turn's calls, and `regex` reads the last message.
- **What doesn't.** When it resumes a transcript that ends at a tool result, Claude Code closes that turn with a synthetic "No response requested." before the case's prompt, so a case tests the lead's answer to a new user turn, not its next move on a script's output. The transcript embeds `SKILL.md` with its paths filled in, so it goes stale with every edit, and resuming writes the continued session beside it.
- **The sandbox.** Bash and Write need the case's `allowed_tools` and `--allow-tools`, or they're withheld and a `max: 0` grader passes vacuously. The run has a temporary home with no `CLAUDE.md`, memory or `gh` login, and a case may set only `EVAL_*` variables, so pre-flight can't run live there. The first eval in a plugin directory needs the owner's assertion of trust: the first-run prompt in a terminal, or `--trust-plugin` given only on the owner's say-so.
- **Cost.** Not measured: `claude plugin eval` stops at a trust step that needs the owner's assertion of trust; the findings above come from Claude Code 2.1.287's code and a $0 run against a local stand-in API.
- **Revisit** when a resumed history can continue its last turn, or for an `ask` the user answers, which does start a new turn: a history ending at the lead's question, the answer as the prompt, and a `tool_used` grader on the rerun with `accept_with`. Build the plugin wrapper outside the repository, run it with `--runs 1 --ablation none --max-cost-usd 2 --no-publish`, and commit no results or transcripts.
