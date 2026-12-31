---
name: dotfiles-setup
description: Sets up dotfiles-claude from a cloned repository into ~/.claude. Use when the user asks to "setup dotfiles", "install dotfiles-claude", or "/dotfiles-setup".
allowed-tools: Bash,Read,Write,Edit,Glob,AskUserQuestion
---

# Dotfiles Setup

Installs dotfiles-claude components from a cloned repository into `~/.claude`.

## Prerequisites

The user must have already cloned the repository to a location other than `~/.claude`:
```bash
git clone https://github.com/sgbett/dotfiles-claude ~/repos/dotfiles-claude
```

The Skills and MCP servers components need [mise](https://mise.jdx.dev) and the Ruby in the clone's `.ruby-version`, which their scripts run on. mise reads that file only when its `idiomatic_version_file_enable_tools` setting includes `ruby`. From the clone:

```bash
mise settings get idiomatic_version_file_enable_tools
mise settings add idiomatic_version_file_enable_tools ruby   # only if the line above doesn't list it
mise install
```

Git tracking (Step 8) needs `jq`.

## Workflow

### Step 1: Locate Source Repository

Ask the user for the path to their cloned dotfiles-claude repository:

```
Where is your dotfiles-claude clone?
Default: ~/repos/dotfiles-claude
```

Validate the path exists and contains expected files (CLAUDE.md, settings.json).

### Step 2: Check Target Directory

Verify `~/.claude` exists. If not, create it:
```bash
mkdir -p ~/.claude
```

### Step 3: Select Components

Ask with AskUserQuestion whether to install everything (recommended) or choose. To choose, show the table numbered and ask for the numbers to leave out, as a plain message: AskUserQuestion takes at most four options, and there are eight components.

**Components:**
| Component | Path | Description |
|-----------|------|-------------|
| Core config | `CLAUDE.md`, `settings.json`, `.gitignore` | Essential configuration |
| Profiles | `profiles/` | Practice bundles that `CLAUDE.md` imports — install with Core config, or its `@import`s dangle |
| Agents | `agents/` | Sub-agent definitions (white-hat, technical-analyst) |
| Skills | `skills/`, `.ruby-version`, `scripts/vendor-setup.sh` | User-level skills (/new-project-rails, etc.), the Ruby their scripts run on, and the script that clones the vendored architecture skills |
| Commands | `commands/` | Custom slash commands |
| MCP servers | `mcp/`, `.ruby-version` | Custom MCP servers (ruby-fetch) and the Ruby they run on |
| Playbooks | `playbooks/` | Formalised procedures |
| Documentation | `docs/`, `SKILLS.md`, `NEW-PROJECT-RAILS.md` | Reference docs |

### Step 4: Handle Collisions

For each file/directory being installed, check if it already exists in `~/.claude`.

**If collision detected**, ask the user (per-item or batch):

```
~/.claude/skills/ already exists. How should I handle this?

Options:
- Replace: Delete existing and copy new
- Merge: Copy new files, keep existing (no overwrite)
- Skip: Don't install this component
```

For directories, offer these options. For individual files, Replace or Skip.

### Step 5: Install Components

Copy selected components based on collision resolution. Write `<component>` without the table's trailing slash: with it, macOS `cp` spills the folder's contents into `~/.claude`, and `rm -rf` can follow a linked folder and empty it.

```bash
# Replace - remove existing first
rm -rf ~/.claude/<component>
cp -RP <source>/<component> ~/.claude/

# Merge - copy without overwriting
cp -RPn <source>/<component>/* ~/.claude/<component>/

# Skip - do nothing
```

Use `-RP`, never `-r`: `-P` copies symlinks as symlinks, whereas macOS `cp -r` follows them. That would turn the vendored skill links in `skills/` into copies of whatever the source clone's `vendor/` holds (or drop them when it has none), outside the pin. On macOS a Merge's `cp -RPn` exits 1 whenever it skips an existing entry; that's the point of a Merge, not a failure.

**Core config files** (CLAUDE.md, settings.json, etc.) are handled individually:
- If exists and different: show diff, ask Replace/Skip
- If exists and same: skip silently
- If doesn't exist: copy

`.ruby-version` (part of Skills and of MCP servers) and `scripts/vendor-setup.sh` (part of Skills) are handled the same way, the script into `~/.claude/scripts/` (`mkdir -p` it first).

**MCP servers** also need registering. Unless `claude mcp get ruby-fetch` finds it already:

```bash
claude mcp add --scope user ruby-fetch -- mise -C ~/.claude exec -- ruby ~/.claude/mcp/ruby-fetch/server.rb
```

Through mise, the server runs on `~/.claude`'s Ruby rather than whichever `ruby` the current project chooses.

### Step 6: Set Up Vendored Skills

If Skills was installed (Replace or Merge), the architecture skills in `~/.claude/skills/` (`architecture-review`, `specialist-review` and the rest) are symlinks into `~/.claude/vendor/ai-software-architect`, which doesn't exist yet on a fresh machine. Set it up in three checks: if check 1 fails, skip check 2; run check 3 either way.

**1. The installed script is the repository's.** If the user kept their own `~/.claude/scripts/vendor-setup.sh` in Step 5, its pin isn't the repository's:

```bash
cmp -s <source>/scripts/vendor-setup.sh ~/.claude/scripts/vendor-setup.sh
```

If this fails, don't run the script. Warn the user that the installed `vendor-setup.sh` isn't the pinned one, and report the vendored skills as not set up.

**2. Run it in the target:**

```bash
bash ~/.claude/scripts/vendor-setup.sh
```

- **Exit 0:** it cloned the pinned fork, or the existing clone is already at the pin.
- **Exit 1, existing clone:** `~/.claude/vendor/ai-software-architect` is off the pin (another `origin`, another commit, or uncommitted changes). Show the user the script's output, which names each failed check and the commands to fix it. Don't run those commands or change the clone — that's the user's call.
- **Exit 1, no clone:** the clone failed (network, or the pin isn't on the fork's `main`) and the script left nothing behind. Show the user its output; the architecture skills won't resolve until it succeeds.

**3. Every vendored skill is the source's symlink and resolves.** A Merge keeps whatever was already in `~/.claude/skills/`, such as a real directory from an earlier `cp -r`, which the pin doesn't govern:

```bash
[ -L ~/.claude/skills ] && echo "not installed: ~/.claude/skills is itself a symlink"
for src in <source>/skills/*; do
  [ -L "$src" ] || continue
  dst=~/.claude/skills/$(basename "$src")
  [ -L "$dst" ] && [ "$(readlink "$dst")" = "$(readlink "$src")" ] && [ -e "$dst" ] \
    || echo "not linked to the pinned clone: $dst"
done
```

It prints nothing when every link is right. Otherwise list what it printed for the user and don't report the pin; a wrong entry is fixed by removing it and copying the source's link (`cp -RP <source>/skills/<name> ~/.claude/skills/`), which is the user's call.

### Step 7: Link Non-code Project Conventions

If Documentation was installed, `/opt/claude/CLAUDE.md` should be a symlink to `~/.claude/docs/personal-projects.md`, so every session under `/opt/claude` loads it:

```bash
target="$HOME/.claude/docs/personal-projects.md"
link=/opt/claude/CLAUDE.md
[ "$(readlink "$link")" = "$target" ] && echo "already linked"
```

- **Already linked:** nothing to do.
- **`/opt/claude` doesn't exist:** skip and tell the user; creating it under `/opt` needs `sudo`, which is their call.
- **`$link` exists but isn't that symlink:** show it and ask Replace/Skip.
- **Otherwise:** `ln -s "$target" "$link"`.

### Step 8: Set Up Git Tracking (Optional)

Ask if they want to track their ~/.claude with git:

```
Would you like to set up git tracking for ~/.claude?
This lets you sync changes with the dotfiles-claude repo.
```

If `~/.claude/.git` already exists, don't run the block below: its reset would move that clone's branch and drop any commits it hasn't pushed. An install made before this step restored `.gitignore` may lack it, so run `[ -e .gitignore ] || git restore -- .gitignore` from `~/.claude`, then only the check in 3. If it lists missing files, show them to the user, who may have left them out on purpose. Then go to Step 9.

Otherwise, if yes, first look for links and files of the user's own where the repository has a folder, and folders of theirs where it has a file or a link:

```bash
git -C <source> fetch -q origin
git -C <source> ls-tree -rt origin/master | while read -r mode type hash name; do
  p="$HOME/.claude/$name"
  case $type in
    tree) [ -L "$p" ] || { [ -e "$p" ] && [ ! -d "$p" ]; } ;;
    *) [ -d "$p" ] && [ ! -L "$p" ] ;;
  esac && echo "$p"
done
```

If it prints any, don't set up git tracking: git can't hold both, so staging the user's would delete the repository's files at that path. Show them the paths; tracking has to wait until they move them. If it prints nothing:

```bash
cd ~/.claude
git init
git remote add origin https://github.com/sgbett/dotfiles-claude
git fetch origin
git reset origin/master
git branch -m master
git branch --set-upstream-to=origin/master master
```

The index now holds the whole repository, so every file Step 5 didn't copy counts as deleted, and `git add -A` or `git commit -a` would delete it from the repository. Before anything is staged:

**1. Leave out the components the user left out in Step 3 or chose to Skip in Step 4.** This means whole components: a single file of their own that they kept needs nothing. With none, go to 2. A sparse checkout keeps those paths out of the working tree, including files added to them later. Where the user already has files in one, ask first: git keeps a file that differs from the repository's, but removes one that is identical, now or at a later pull. Pass one `'!/<path>'` for each path in the table's row for that component, with a trailing `/` on a directory, but never `.gitignore`, which keeps private files out of the repository. Leave out `.ruby-version` only when both Skills and MCP servers are left out. Without Skills, add `'!/scripts/hooks/'` too: the hook needs `skills/` and would stop every commit. Without Agents and Skills, for example:

```bash
git sparse-checkout set --no-cone '/*' '!/agents/' '!/skills/' '!/scripts/vendor-setup.sh' '!/scripts/hooks/'
```

It warns about paths "not up to date" where the user has their own version of a file; those are left as they are.

**2. Restore the rest,** such as `.gitignore`, `.gitattributes` and `scripts/hooks/pre-commit`, which belong to no component or weren't copied. `checkout-index` never replaces what is there, where `git restore` would swap a linked folder for a real one:

```bash
git ls-files -d -z | git checkout-index -u -z --stdin
```

**3. Check.** Only the last line prints anything when all is well:

```bash
git ls-files -d
for f in .credentials.json history.jsonl projects/x; do git check-ignore -q "$f" || echo "$f isn't ignored"; done
git show origin/master:.gitignore | grep -vE '^(#|$)' | grep -vxFf .gitignore
git status --short
```

If the second or third line prints anything, the user kept a `.gitignore` of their own, and private files could be staged: stop, and ask them to add the entries it lacks before anything is staged. Show them the status: it should list only files they kept or added themselves. A `settings.json` of their own is among them, and any key it holds under `env` would be committed with it. Anything else means the source clone is behind `origin/master`, so pull it and copy those files again.

### Step 9: Configure the Settings Filter and the Hook

Only when `~/.claude` is a clone (Step 8 set up git tracking), and before anything in it is staged. The `strip-automode` filter keeps machine-local settings out of the repository. Its config, the copy of `scripts/automode-filter` it runs and the hook dispatcher live in `.git/`, where neither a clone nor `git init` puts them. Run each block from `~/.claude`. Updating the filter after `scripts/automode-filter` changes on `master`, or the dispatcher after SETUP.md's command changes, means re-running this step.

**1. Restore `.gitattributes` and check for `jq`.** `.gitattributes` gives `settings.json` the filter. Step 8 restores it, but a clone made another way may lack it. Git reads the index's copy while the file is missing, but staging its deletion (`git add -A`) drops the filter, and the machine-local settings would go with the next staging of `settings.json`. First check that `jq`, which the filter runs, is installed, and whether `.gitattributes` has local edits:

```bash
cd ~/.claude
command -v jq
[ -e .gitattributes ] && ! git diff --quiet -- .gitattributes && git diff -- .gitattributes
```

If `jq` is missing, stop and ask the user to install it (`brew install jq` on macOS, `apt install jq` on Linux); don't configure the filter without it. If the last line prints a diff, show it to the user and ask Replace/Skip: on Skip leave the file as it is, and the check in 4 says if it no longer gives `settings.json` the filter. Otherwise, or on Replace, restore it from the index (with no edits this changes nothing):

```bash
git restore -- .gitattributes
```

**2. Install the filter and configure it.** The filter runs on every git command that reads or writes `settings.json`, a checkout included, so it runs from a copy in the git directory rather than from the checked-out tree: checking out a branch that changes `scripts/automode-filter` doesn't run that branch's version. The copy is taken from `master`, not `HEAD`, so it is the merged script whichever branch is checked out when this step runs. The script finds its saved block through `git rev-parse --git-common-dir`, so it works the same from there.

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

The copy is written to a temporary file and moved into place, so a failed copy leaves any working filter as it was; `refs/heads/master` names the branch even where a tag is also called `master`. If it prints that it couldn't copy, stop and tell the user.

**3. Install the hook dispatcher** with the command in `<source>/SETUP.md`, under "Keeping marked documents in step". If `~/.claude/.git/hooks/pre-commit` already exists and differs from what that command writes, show it to the user and ask Replace/Skip; the command leaves an existing hook alone, so on Replace remove it first. Never set `core.hooksPath`. The dispatcher does nothing until `scripts/hooks/pre-commit` is in the tree, and that hook runs on the Skills component's `skills/_support` and `skills/repo-consistency`.

**4. Check both are in place.** It prints nothing when they are:

```bash
cd ~/.claude
gd=$(git rev-parse --git-common-dir)
[ "$(git check-attr filter -- settings.json)" = "settings.json: filter: strip-automode" ] || echo "settings.json has no strip-automode attribute"
{ [ "$(git config --get filter.strip-automode.clean)" = 'sh "$(git rev-parse --git-common-dir)/automode-filter" clean' ] &&
  [ "$(git config --get filter.strip-automode.smudge)" = 'sh "$(git rev-parse --git-common-dir)/automode-filter" smudge' ] &&
  [ "$(git config --get filter.strip-automode.required)" = true ]; } || echo "the filter isn't configured as in 2"
git cat-file blob refs/heads/master:scripts/automode-filter | cmp -s - "$gd/automode-filter" || echo "the filter's copy in $gd isn't master's scripts/automode-filter"
[ "$(printf '{}' | sh "$gd/automode-filter" clean)" = "{}" ] || echo "the filter script doesn't run"
[ -z "$(git config --get core.hooksPath)" ] || echo "core.hooksPath is set, so .git/hooks isn't read"
[ -x "$gd/hooks/pre-commit" ] && grep -q 'scripts/hooks/pre-commit' "$gd/hooks/pre-commit" || echo "no hook dispatcher (a pre-commit hook of the user's own, if kept at 3, doesn't run the in-step check)"
[ ! -e scripts/hooks/pre-commit ] || [ -x scripts/hooks/pre-commit ] || echo "scripts/hooks/pre-commit isn't executable, so every commit stops"
```

Otherwise list what it printed for the user and don't report them as in place. A `core.hooksPath` set with `--global` belongs to the user's other repositories too, so unsetting it is their call.

### Step 10: Report Results

```
✓ Dotfiles setup complete

Installed components:
  ✓ Core config (CLAUDE.md, settings.json, .gitignore)
  ✓ Profiles
  ✓ Agents
  ✓ Skills
  ✓ Commands
  ✓ MCP servers (ruby-fetch, registered)
  ✓ Playbooks
  ✓ Documentation

Vendored skills: ai-software-architect at its pin
Non-code conventions: /opt/claude/CLAUDE.md linked
Git tracking: Enabled
Settings filter: in place
Commit hook: active

Next steps:
  - Review ~/.claude/CLAUDE.md and customise for your preferences
  - Check ~/.claude/SKILLS.md for available skills
  - Run /help to see available commands
```

Report the filter as in place, and the hook's dispatcher as installed, only when Step 9's check printed nothing; otherwise name what it printed. Report the hook as active only when `~/.claude/scripts/hooks/pre-commit` exists. Without Skills, Step 8 leaves it out: then the line reads `Commit hook: dispatcher installed; inactive without Skills`. Report "at its pin" only when all three Step 6 checks passed. Otherwise the line says which failed: the installed script isn't the repository's (not run), the clone is off the pin or failed (with the script's output), or the skills listed by check 3 aren't linked to the pinned clone.

## Error Handling

| Error | Resolution |
|-------|------------|
| Source path doesn't exist | Ask for correct path |
| Source missing expected files | Warn, confirm it's the right repo |
| Permission denied | Suggest checking permissions |
| Git init fails | Continue without git tracking, warn user |
| Installed `vendor-setup.sh` differs from the source's | Don't run it; warn that it isn't the pinned script (Step 6) |
| `vendor-setup.sh` exits 1 | Show its output; never change the vendor clone (Step 6) |
| A vendored skill isn't the source's symlink | List it; don't report the pin (Step 6) |
| `jq` missing, or Step 9's check prints anything | Don't report the filter and hook as in place; tell the user what's missing (Step 9) |

## Notes

- Never overwrite `.credentials.json`, `history.jsonl`, `projects/`, `plugins/`, or other runtime data
- The `.gitignore` from the repo protects these files
- For merge operations, existing files take precedence (no overwrite)
