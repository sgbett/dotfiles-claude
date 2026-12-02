# Setting up dotfiles-claude

Two ways to install these dotfiles, depending on whether you want to manage them as a git repo.

## Option A: Clone directly into ~/.claude (recommended for contributors)

Clone the repository directly to `~/.claude`. This gives you a fully git-tracked configuration that you can push changes back to.

```bash
# Back up any existing config
mv ~/.claude ~/.claude.backup

# Clone directly
git clone https://github.com/sgbett/dotfiles-claude ~/.claude

# Restore any runtime data you want to keep
cp ~/.claude.backup/.credentials.json ~/.claude/
cp ~/.claude.backup/history.jsonl ~/.claude/
cp -r ~/.claude.backup/projects ~/.claude/
```

**Pros:** Full git integration, easy to contribute changes back
**Cons:** Must back up/restore existing runtime data manually

---

## Option B: Use /dotfiles-setup command (recommended for users)

Clone the repository to your preferred location, then use the setup command to install components selectively.

```bash
# Clone to your repos folder
git clone https://github.com/sgbett/dotfiles-claude ~/repos/dotfiles-claude

# Open Claude Code and run the setup command
claude
/dotfiles-setup
```

The command will:
1. Ask for your clone location
2. Let you select which components to install (checkboxes)
3. Handle collisions (replace/merge/skip)
4. Clone the vendored architecture skills at their pin, when you install Skills (see [Vendor dependencies](#vendor-dependencies))
5. Optionally set up git tracking

**Pros:** Selective installation, handles existing files gracefully, preserves runtime data
**Cons:** Requires Claude Code to be running

---

## Vendor dependencies

The architecture skills (`skills/architecture-review`, `skills/specialist-review` and the other symlinks into `vendor/`) come from [bettison-org/ai-software-architect](https://github.com/bettison-org/ai-software-architect), a fork of [codenamev/ai-software-architect](https://github.com/codenamev/ai-software-architect), at the commit pinned as `PIN` in `scripts/vendor-setup.sh`. The clone lives in `vendor/` (gitignored). After cloning, run:

```bash
./scripts/vendor-setup.sh
```

With no `vendor/ai-software-architect`, it clones the fork at `PIN`, and leaves no clone if `PIN` isn't a commit on the fork's `main`. With an existing clone, it only checks it: `origin` is the fork, `HEAD` is `PIN` and the tree is clean. Each failed check is printed with the commands to fix it, the script exits 1, and the clone is left unchanged.

### Reviewing and bumping the pin

The fork is never pulled. Its skills run with this config's permissions, and their scripts run as bash under a broad allowlist, so every change is reviewed before `PIN` moves.

1. Check the clone is at the current pin (`./scripts/vendor-setup.sh` prints OK), then fetch:
   ```bash
   cd vendor/ai-software-architect
   PIN=$(git rev-parse HEAD)
   MAIN=refs/remotes/origin/main
   git fetch origin
   ```
   `MAIN` is the full ref name because a tag called `origin/main` would take precedence over the short form.
2. Review everything between the pin and the fork's `main`:
   ```bash
   git log --oneline "$PIN".."$MAIN"
   git diff --stat --summary "$PIN" "$MAIN"
   git diff --text "$PIN" "$MAIN" -- .claude/skills .architecture .install-manifest
   ```
   The `--stat --summary` has no pathspec, so a change anywhere shows up, `.gitattributes` included. `--summary` lists added, removed and renamed files, and mode and symlink changes (`mode 120000` is a symlink). The full diff covers what becomes a skill or is installed into projects by `/setup-architect`; `--text` stops a `-diff` attribute hiding a change as "Binary files differ". Read every changed file under `.claude/skills/`, its scripts included. If a skill is added or removed, the same PR updates the tracked `skills/` symlinks, the contributed-content list in `skills/repo-consistency/SKILL.md` and `README.md`.
3. Bump `PIN` in `scripts/vendor-setup.sh` to the reviewed commit (`git rev-parse "$MAIN"`) in a PR. Only a commit on the fork's `main` is accepted.
4. After the PR merges, from the repo root, move the clone, re-run the script and check every `skills/` link resolves (the `find` prints nothing):
   ```bash
   git -C vendor/ai-software-architect switch --detach <new PIN>
   ./scripts/vendor-setup.sh
   find skills -maxdepth 1 -type l ! -exec test -e {} \; -print
   ```

On other machines, once they pull the bump, the script reports the clone as off the pin and prints the commands to move it.

---

## Keeping marked documents in step

Some facts are stated in more than one file on purpose, such as a procedure an agent runs from two places. A pre-commit hook, `scripts/hooks/pre-commit`, stops a commit that changes one copy without the others. Install it once per clone, from the repository's root:

```bash
git config core.hooksPath scripts/hooks
```

The setting belongs to the clone and is shared by its worktrees; the path is relative, so each worktree runs its own branch's copy of the hook. It replaces `.git/hooks`, whose hooks then no longer run. Never set it with `--global`, which would run this repository's hooks in every other one.

**Markers.** Each copy is a block between two markers, each on a line of its own, that share a label of `a-z`, `0-9` and `-`. Markdown and Ruby files are read; no other kind is.

```markdown
<!-- in-step: rails-setup -->
...
<!-- /in-step: rails-setup -->
```

```ruby
# in-step: rails-setup
...
# /in-step: rails-setup
```

A commit that changes any block of a label, a line deleted inside it included, must change every other block of that label too. A label with one block fails, as does a marker left unclosed, opened inside another block, closed under another label, or not written as above. A marker inside a fenced code block or inline code is not one. The hook reads only what the commit records, from git's index and never the working tree, so `commit -a`, `commit -- <paths>` and partial staging are each judged on what they commit.

**When it stops a commit,** it names the label and each block's path and lines: bring the others into step and stage them in the same commit. Bypassing it is the owner's call alone, with `git commit --no-verify`. A fault in the hook itself, such as git missing or output it can't read, is reported as one and stops the commit too.

**Why it is built here** rather than taken from `slnc/ifchange`: there are two groups to keep, the repository already runs Ruby and `rspec`, and every commit would otherwise depend on an outside tool.

**Limits.** It runs only locally, where it is installed: nothing checks a push or a pull request. A branch older than the hook has no `scripts/hooks/`, so a worktree on one runs no hook at all. An amend is judged against the commit it replaces, so one that touches one side of a group fails, even when the amended commit changes both.

---

## What gets installed

| Item | Description |
|------|-------------|
| `CLAUDE.md` | Personal instructions loaded into every session |
| `SKILLS.md` | Skills reference documentation |
| `NEW-PROJECT-RAILS.md` | Rails project setup guide |
| `settings.json` | MCP server configuration |
| `skills/` | User-level skills (invoke with `/skill-name`) |
| `scripts/vendor-setup.sh` | Clones the vendored architecture skills at their pin (installed and run with `skills/`) |
| `commands/` | Custom slash commands |
| `mcp/` | Custom MCP servers |
| `playbooks/` | Formalised procedures |
| `docs/` | Reference documentation |
| `.ruby-version` | Ruby version, which mise reads |

## What gets preserved

Your existing runtime data remains untouched (protected by `.gitignore`):
- `.credentials.json` - Authentication credentials
- `history.jsonl` - Command history
- `cache/` - Cached data
- `projects/` - Project-specific settings
- `plugins/` - Installed plugins
- `specs/` - Project specifications
