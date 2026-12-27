<!-- profiles/git-workflow.md — portable git/PR conventions -->

# Git workflow

Portable git and pull-request conventions — safe to adopt standalone, imported by a global or project `CLAUDE.md` or vendored verbatim into a protected repository's `.claude/rules/`, so every collaborator's checkout carries them. No dependency on private skills or paths. The source is `profiles/git-workflow.md` in sgbett/dotfiles-claude: change it there first, then every copy.

- Default branch: `master` (not `main`)
- **Tier.** A **protected** repository is one that other committers work in or that production depends on; any other is **personal**. The declaration is the file `.claude/rules/git-workflow.md` at the root of the repository being worked in: check that it exists, since this profile is also imported globally and having its text in context does not make a repository protected.
- **Landing.** Work tracked by an issue goes by PR in any repository. Work with no issue may be committed straight to `master` in a personal repository; **a protected one lands every change via PR — never push directly to `master`** (code, docs, ADRs, plans alike). Each piece of work that goes by PR gets its own branch, cut from the branch its PR targets. A push to `master` rejected by a ruleset (GH013) means open a PR, never route around it.
- **Tier line.** A repository with a genuine difference states it in one line of its `CLAUDE.md`, `Git tier: <protected|personal>; <difference>` (`Git tier: personal; every change goes by PR`); any other has no such line.
- **Never close a PR without explicit instruction** — if a PR isn't right, fix it, don't close it.
- **Commit messages:** [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`/`fix:`/`docs:`/`refactor:`/…; `!` for breaking changes; scope optional).
- **Merge strategy:** merge commits — never squash, never fast-forward. `git log --first-parent master` is the one-entry-per-PR view.
- **Keeping a branch current:** rebase it onto its base — never merge the base into it — and only when it conflicts or needs something the base has gained. Push with `git push --force-with-lease --force-if-includes` (a lease alone is defeated by a background fetch); any other checkout of the branch then fetches and resets to it. A project base (`project/<id>/master`) is the one exception, since its ruleset forbids rewriting it: `master` is merged into it by PR, and when the two conflict the PR's branch is cut from the project base and holds only the merge of `master`. Its other work branches still rebase onto it.
- **Force-push your own branch only.** Never `master`, a release branch, a project base (`project/<id>/master`), or a branch someone else is working on: a branch with another active committer is theirs until they say otherwise, and yours again once their work on it is done.
- **Never push while auto-merge is on** — it would merge on green with nobody looking. Turn it off first (`gh pr merge --disable-auto`).
- **Cite PRs and paths, not commit hashes,** in anything that outlives a rebase — issues, checklists, PR bodies.
- **Never use `git revert`.** Work not yet landed is undone with `git reset` (`--soft` keeps changes staged); landed work is fixed forward, since the default branch takes no rewrite.
- No git submodules.
- **Enforcement assets:** `profiles/git-workflow/` in sgbett/dotfiles-claude holds the ruleset templates and the setup runbook; a protected repository applies the templates and vendors the runbook.
