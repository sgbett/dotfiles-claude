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

Then, from `~/.claude` and before you stage anything:

1. Install the skills' Ruby with mise, as the [prerequisites of `/dotfiles-setup`](commands/dotfiles-setup.md#prerequisites) say.
2. Run `./scripts/vendor-setup.sh` (see [Vendor dependencies](#vendor-dependencies)).
3. Register the `ruby-fetch` MCP server: `claude mcp add --scope user ruby-fetch -- mise -C ~/.claude exec -- ruby ~/.claude/mcp/ruby-fetch/server.rb`.
4. Link the non-code project conventions, as [Step 7](commands/dotfiles-setup.md#step-7-link-non-code-project-conventions) does.
5. Configure the settings filter and install the hook, as [Step 9](commands/dotfiles-setup.md#step-9-configure-the-settings-filter-and-the-hook) does.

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
2. Let you leave out components you don't want
3. Handle collisions (replace/merge/skip)
4. Clone the vendored architecture skills at their pin, when you install Skills (see [Vendor dependencies](#vendor-dependencies))
5. Optionally set up git tracking, with the settings filter and the commit hook's dispatcher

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

Some facts are stated in more than one file on purpose, such as a procedure an agent runs from two places. A pre-commit hook, `scripts/hooks/pre-commit`, stops a commit that changes one copy without the others. Install it once per clone, from any of its worktrees, as a dispatcher in the clone's shared hooks directory:

```bash
hook="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/pre-commit"
if [ -e "$hook" ] || [ -L "$hook" ]; then
  echo "$hook already exists: merge the dispatcher into it by hand" >&2
else
cat > "$hook" <<'EOF'
#!/bin/sh
check="$(git rev-parse --show-toplevel)/scripts/hooks/pre-commit" || exit 1
[ -x "$check" ] && exec "$check"
[ -e "$check" ] || exit 0
echo "pre-commit: $check is not executable" >&2
exit 1
EOF
chmod 755 "$hook"
fi
```

The dispatcher runs the committing worktree's own `scripts/hooks/pre-commit`, so each branch is checked by its own copy. When that file is absent the commit goes ahead unchecked; when it is present but not executable the commit stops. Hooks and the settings filter run from copies in the git directory, except this in-step check, which is the committing worktree's own: every other hook stays in `.git/hooks` and keeps running, and the filter runs from the copy [Step 9 of `/dotfiles-setup`](commands/dotfiles-setup.md#step-9-configure-the-settings-filter-and-the-hook) installs. That keeps a checkout from running a branch's hook or filter, but doesn't make an untrusted branch safe to check out in `~/.claude`, whose checked-out tree is the live configuration Claude Code loads, and committing on a branch runs that branch's check. If the clone already has a `pre-commit` hook, merge the two by hand rather than overwrite it. Never set `core.hooksPath` for this: in the clone it would take every hook from the checked-out tree and stop `.git/hooks` being read, and with `--global` it would run this repository's hooks in every other one.

**Markers.** Each copy is a block between two markers, each on a line of its own, that share a label of `a-z`, `0-9` and `-`. Markdown and Ruby files are read; no other kind is. A Markdown marker is indented three spaces at most, as a code fence is: one indented further is code, such as an example in a list item, and not a marker.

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

A commit that changes any block of a label, a line deleted inside it included, must change every other block of that label too. Blocks are compared by their text, as HEAD and the commit hold it, never by git's diff. A block added whole joins its group, and one removed whole leaves it, without the others changing, but not both in one commit, which reads as a block rewritten: a block moved to another file passes only with its text unchanged. A block that leaves with its text kept, its markers removed, its lines wrapped in a code fence or its file renamed to a kind that isn't read, counts as a change to its label, and so, wrongly, does one removed whole whose content still stands unmarked elsewhere in its file. A label with one block fails, as does a marker left unclosed, opened inside another block, closed under another label, or not written as above (a misspelt `in-step` such as `instep` or `in-step :` included), and a Markdown code fence left open over a marker. In Markdown, a marker inside a fenced code block or inline code is not one; Ruby has no such exemption, so any line shaped like a marker counts, even inside a string or heredoc. The hook reads only what the commit records, from git's index and never the working tree, so `commit -a`, `commit -- <paths>` and partial staging are each judged on what they commit.

It is there to catch drift made by accident, not to defeat a workaround: an edit can still slip through behind markers indented as code, when the block's old text is re-added as a new block, or when the block leaves its group unmarked.

**When it stops a commit,** it names the label and each block's path and lines, and any block that left the group by its lines in HEAD: bring the others into step and stage them in the same commit. Bypassing it is the owner's call alone, with `git commit --no-verify`. A fault in the hook itself, such as git missing or output it can't read, is reported as one and stops the commit too.

**Why it is built here** rather than taken from `slnc/ifchange`: there are two groups to keep, the repository already runs Ruby and `rspec`, and every commit would otherwise depend on an outside tool.

**Limits.** It runs only locally, where it is installed: nothing checks a push or a pull request. It runs only when `git commit` makes the commit: a rebase, a cherry-pick and a clean `git merge` don't run pre-commit (a conflicted merge finished with `git commit` does), so a conflict resolved during a rebase lands unchecked. A branch older than the hook has no `scripts/hooks/`, so a worktree on one runs no check at all. An amend is judged against the commit it amends, so one that touches one side of a group fails, even when the amended commit changes both. A branch checked out from someone else's fork runs that branch's own check when you commit on it. It judges one commit at a time, so a block can leave its group in one commit and rejoin it in a later one with other text, and neither commit fails.

---

## What gets installed

| Item | Description |
|------|-------------|
| `CLAUDE.md` | Personal instructions loaded into every session |
| `SKILLS.md` | Skills reference documentation |
| `NEW-PROJECT-RAILS.md` | Rails project setup guide |
| `settings.json` | Permissions, model and other settings |
| `profiles/` | Practice bundles that `CLAUDE.md` imports |
| `agents/` | Sub-agent definitions |
| `skills/` | User-level skills (invoke with `/skill-name`) |
| `scripts/vendor-setup.sh` | Clones the vendored architecture skills at their pin (installed and run with `skills/`) |
| `commands/` | Custom slash commands |
| `mcp/` | Custom MCP servers (registered with `claude mcp add`) |
| `playbooks/` | Formalised procedures |
| `docs/` | Reference documentation |
| `.ruby-version` | The Ruby the skills' scripts and `ruby-fetch` run on, which mise reads (installed with `skills/` or `mcp/`) |

## What gets preserved

Your existing runtime data remains untouched (protected by `.gitignore`):
- `.credentials.json` - Authentication credentials
- `history.jsonl` - Command history
- `cache/` - Cached data
- `projects/` - Project-specific settings
- `plugins/` - Installed plugins
- `specs/` - Project specifications
