---
name: dotfiles-setup
description: Finishes setting up a machine once dotfiles-claude is cloned to ~/.claude, doing what the clone can't. Use when the user asks to "setup dotfiles", "finish the dotfiles setup", or "/dotfiles-setup".
allowed-tools: Bash,Read,Edit,AskUserQuestion
---

# Dotfiles Setup

Does what cloning this repository to `~/.claude` leaves undone. The clone comes first, as `SETUP.md` says; this command never makes one, nor copies files into `~/.claude`.

Each step changes only what isn't in place yet, so re-run it whenever the vendored pin, `scripts/automode-filter` or the hook dispatcher changes. A step that fails doesn't stop the others, except step 1.

## Step 1: Check the Clone

```bash
cd ~/.claude && [ "$(git rev-parse --show-toplevel)" = "$(pwd -P)" ] || echo "~/.claude isn't a git clone"
git config --get remote.origin.url
git diff-index --name-only --diff-filter=DT HEAD --
git status --porcelain -- .gitignore .gitattributes
for c in jq mise; do command -v "$c" >/dev/null || echo "$c isn't installed"; done
```

It should print only the URL of `sgbett/dotfiles-claude` or a fork of it. Otherwise stop, change nothing and tell the user:

- **Not a clone, or of something else:** `SETUP.md` says how to make one.
- **Files listed:** they are missing, replaced by something of another kind (a folder where the repository has a link), or, for `.gitignore` and `.gitattributes`, changed. An earlier version of this command could leave them so. `git add -A` would then delete them from the repository or stage private files, so stage nothing; restoring them or cloning afresh is the user's call.
- **`jq` or `mise` missing:** the user installs it (`brew install` on macOS; `apt install jq` and [mise's own instructions](https://mise.jdx.dev) on Linux).

## Step 2: Install Ruby

The skills' scripts and `ruby-fetch` run on the Ruby in `.ruby-version`, which mise reads only when its `idiomatic_version_file_enable_tools` setting includes `ruby`. Allow several minutes, as mise may compile it:

```bash
cd ~/.claude
mise settings get idiomatic_version_file_enable_tools
mise settings add idiomatic_version_file_enable_tools ruby   # only if the line above doesn't list it
mise install
```

## Step 3: Clone the Vendored Skills

The architecture skills in `skills/` are symlinks into `vendor/`, which isn't tracked:

```bash
cd ~/.claude
./scripts/vendor-setup.sh
find skills -maxdepth 1 -type l ! -exec test -e {} \; -print
git diff --raw HEAD -- skills | sed -n '/^:120000/p'
```

The script clones the pinned fork, or checks the clone already there. If it exits 1, show its output, which names each failed check and the commands to fix it; running those is the user's call. The `find` lists any skill whose link doesn't resolve, and the `git diff` any link that isn't the repository's, which would load a skill from outside the pinned clone: show it, and leave it to the user.

## Step 4: Register the MCP Server

Read the user-scope entry itself, since `claude mcp get` shows a project's own entry in its place:

```bash
jq -c '.mcpServers["ruby-fetch"] | del(.env)' ~/.claude.json
```

If that is `null`, run the `claude mcp add` command in `mcp/ruby-fetch/README.md`. If it is a different command, show both and ask Replace/Keep; Replace runs `claude mcp remove --scope user ruby-fetch` first.

## Step 5: Link the Non-code Project Conventions

`/opt/claude/CLAUDE.md` should be a symlink to `~/.claude/docs/personal-projects.md`, so every session under `/opt/claude` loads it:

```bash
target="$HOME/.claude/docs/personal-projects.md"
link=/opt/claude/CLAUDE.md
[ "$(readlink "$link")" = "$target" ] && echo "already linked"
```

- **Already linked:** nothing to do.
- **`/opt/claude` doesn't exist:** skip and tell the user; creating it under `/opt` needs `sudo`, which is their call.
- **`$link` exists but isn't that symlink:** show it and ask Replace/Skip.
- **Otherwise:** `ln -s "$target" "$link"`.

## Step 6: Configure the Settings Filter and the Hook

The `strip-automode` filter keeps machine-local settings out of the repository, so this comes before anything in the clone is staged. Its config, the copy of `scripts/automode-filter` it runs and the hook dispatcher live in `.git/`, where a clone doesn't put them.

**1. Install the filter and configure it.** The filter runs on every git command that reads or writes `settings.json`, a checkout included, so it runs from a copy in the git directory rather than from the checked-out tree: checking out a branch that changes `scripts/automode-filter` doesn't run that branch's version. The copy is taken from `master`, not `HEAD`, so it is the merged script whichever branch is checked out when this step runs.

```bash
cd ~/.claude
gd=$(git rev-parse --git-common-dir)
if t=$(mktemp "$gd/automode-filter.XXXXXX") && git cat-file blob refs/heads/master:scripts/automode-filter > "$t" && mv "$t" "$gd/automode-filter"; then
  git config filter.strip-automode.clean 'sh "$(git rev-parse --git-common-dir)/automode-filter" clean'
  git config filter.strip-automode.smudge 'sh "$(git rev-parse --git-common-dir)/automode-filter" smudge'
  git config filter.strip-automode.required true
else
  rm -f "$t"; echo "couldn't copy master's scripts/automode-filter, so nothing was changed"
fi
```

The copy is written to a temporary file and moved into place, so a failed copy leaves any working filter as it was; `refs/heads/master` names the branch even where a tag is also called `master`.

**2. Install the hook dispatcher** with the command in `SETUP.md`, under "Keeping marked documents in step". If `.git/hooks/pre-commit` already exists and differs from what that command writes, show it to the user and ask Replace/Skip; the command leaves an existing hook alone, so on Replace remove it first. Never set `core.hooksPath`.

**3. Check both are in place.** It prints nothing when they are:

```bash
cd ~/.claude
gd=$(git rev-parse --git-common-dir)
[ "$(git check-attr filter -- settings.json)" = "settings.json: filter: strip-automode" ] || echo "settings.json has no strip-automode attribute"
{ [ "$(git config --get filter.strip-automode.clean)" = 'sh "$(git rev-parse --git-common-dir)/automode-filter" clean' ] &&
  [ "$(git config --get filter.strip-automode.smudge)" = 'sh "$(git rev-parse --git-common-dir)/automode-filter" smudge' ] &&
  [ "$(git config --get filter.strip-automode.required)" = true ]; } || echo "the filter isn't configured as in 1"
git cat-file blob refs/heads/master:scripts/automode-filter | cmp -s - "$gd/automode-filter" || echo "the filter's copy in $gd isn't master's scripts/automode-filter"
[ "$(printf '{}' | sh "$gd/automode-filter" clean)" = "{}" ] || echo "the filter script doesn't run"
{ git cat-file blob :settings.json; git cat-file blob HEAD:settings.json; } | jq -es 'any(has("autoMode"))' >/dev/null && echo "settings.json is staged or committed with its autoMode block"
[ -z "$(git config --get core.hooksPath)" ] || echo "core.hooksPath is set, so .git/hooks isn't read"
[ -x "$gd/hooks/pre-commit" ] && grep -q 'scripts/hooks/pre-commit' "$gd/hooks/pre-commit" || echo "no hook dispatcher (a pre-commit hook of the user's own, if kept at 2, doesn't run the in-step check)"
[ ! -e scripts/hooks/pre-commit ] || [ -x scripts/hooks/pre-commit ] || echo "scripts/hooks/pre-commit isn't executable, so every commit stops"
```

A staged `autoMode` block comes out of the index, and stays in the file, with `git add --renormalize settings.json`. A committed one stays in the history even once a later commit drops it: tell the user, and push nothing until they have dealt with it. A `core.hooksPath` set with `--global` belongs to the user's other repositories too, so unsetting it is their call.

## Step 7: Report

One line per step: done, already in place, or not done and why, quoting whatever its check printed. If step 4 registered the server, say that it loads when Claude Code restarts.
