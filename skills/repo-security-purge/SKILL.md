---
name: repo-security-purge
description: Rewrites git history to permanently remove sensitive data. DESTRUCTIVE OPERATION - rewrites commit history. Use when user asks to "purge secrets from history", "remove sensitive data from git history", "clean git history", or "/repo-security-purge". Requires explicit confirmation.
allowed-tools: Bash,Read,Write,Glob,Grep,AskUserQuestion
---

# Repository Security Purge

Permanently removes sensitive data from git history using `git-filter-repo`.

## Prerequisites

### git-filter-repo

If it isn't installed, show these and stop:
```bash
# macOS
brew install git-filter-repo

# pip
pip install git-filter-repo

# Linux
apt install git-filter-repo
```

### Fresh Clone

`git-filter-repo` refuses anything but a fresh clone, because force-pushing a checkout that is behind the remote wipes other people's commits. Step 7 makes the clone. If it refuses, you're in the wrong directory: never add `--force`.

## Workflow

### Step 1: Verify Prerequisites

```bash
git-filter-repo --version
git rev-parse --is-inside-work-tree

# List commits the remote lacks, stashes, and every worktree's uncommitted work
git fetch --prune origin &&
  git log --oneline --ignore-missing --exclude='refs/remotes/*' --all --not \
    --remotes=origin $(git ls-remote --heads --tags origin | cut -f1)
git stash list
git worktree list --porcelain | sed -n 's/^worktree //p' |
  while IFS= read -r w; do echo "$w"; git -C "$w" status --short; done
```

**If the remote lacks any of it:** Show it to the user: the purge works on a fresh clone of the remote, so leaves it out. Stop until they've pushed whatever should be purged with the rest, never `security/`. Check it for secrets first: one the remote hasn't seen is rewritten locally, never pushed. With no remote, have them commit it all, stashes included, and go on.

### Step 2: Back Up the Remote and Scan Its History

From the top of the checkout, with today's date in the name:

```bash
URL=$(git remote get-url origin) &&
  git clone --mirror "$URL" ../repo-backup-20260118 &&
  git -C ../repo-backup-20260118 config --remove-section remote.origin &&
  git -C ../repo-backup-20260118 fsck --connectivity-only
```

If that fails, stop. A remote with another name takes the place of `origin` in the checkout. With no remote, use `.` as the URL and skip Step 10's push: the purge clone becomes the remote.

Scan the mirror, since the checkout may lack some of its refs: run `/repo-security-scan --history` there, Step 7 only as it has no files checked out, with the report in the checkout's `security/` and its `.gitleaks.toml`, if any, as `--config`. If the run ends before Step 7 below, delete the mirror.

### Step 3: Parse Scan Report for History Items

Build the purge list from the report's findings: files, secret patterns, and the commits that introduced them.

**If no history findings:**
```
No secrets found in git history.

Current file issues (if any) can be fixed with /repo-security-clean.
Nothing to purge from history.
```
Exit gracefully.

### Step 4: Identify Items to Purge

Build a list of:

1. **Files to remove entirely:**
   - Private keys (`.pem`, `.key`)
   - Credential files (`.env`, `credentials.json`)
   - Certificates with keys (`.p12`, `.pfx`)

2. **Patterns to scrub from content:**
   - Specific API keys/tokens
   - Passwords
   - Connection strings

Present findings:
```
Secrets found in git history:

Files to remove:
  - certs/server.key (added in abc123, 15 commits ago)
  - config/.env (added in def456, 42 commits ago)
  - secrets/credentials.json (removed in ghi789, but still in history)

Patterns to scrub:
  - API key "sk-abc123..." found in 3 commits
  - Password "hunter2" found in 2 commits
```

### Step 5: LOUD WARNING

Display:

```
╔══════════════════════════════════════════════════════════════════╗
║                    ⚠️  DESTRUCTIVE OPERATION ⚠️                    ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  You are about to REWRITE GIT HISTORY.                          ║
║                                                                  ║
║  This will:                                                      ║
║    • Change ALL commit hashes in the repository                  ║
║    • Break existing clones, forks, and pull requests             ║
║    • Require FORCE PUSH to update remote                         ║
║    • Be IRREVERSIBLE after force push                            ║
║                                                                  ║
║  Items to purge:                                                 ║
║    • 3 files (certs/server.key, config/.env, ...)               ║
║    • 2 secret patterns                                           ║
║                                                                  ║
║  Affected:                                                       ║
║    • 847 commits will be rewritten                               ║
║    • All branches and tags; git notes lose their commits         ║
║                                                                  ║
╚══════════════════════════════════════════════════════════════════╝
```

### Step 6: Require Explicit Confirmation

**Do not proceed with a simple yes/no.** Require the user to type a specific phrase:

```
To proceed, type exactly: PURGE HISTORY

> _
```

Only continue if input matches exactly `PURGE HISTORY`.

Otherwise, abort:
```
Aborted. No changes made.

To clean secrets without rewriting history, use /repo-security-clean instead.
```

### Step 7: Create Purge Clone

```bash
# reftable keeps names differing only in case apart on a Mac;
# pushurl stops a bare `git push` overwriting the backup
git clone --mirror --no-local --ref-format=reftable -c remote.origin.pushurl=none \
  ../repo-backup-20260118 ../repo-purge-20260118
```

### Step 8: Execute Purge

#### Remove Files Entirely

```bash
cd ../repo-purge-20260118 || exit 1

# Specific files
git-filter-repo --invert-paths --path certs/server.key --path config/.env

# By pattern
git-filter-repo --invert-paths --path-glob '*.pem' --path-glob '*.key'
```

#### Scrub Sensitive Content

This skips binary files: remove those entirely instead. The replacements file lists the secrets in plain text, so keep it out of the working tree: write it to a directory only you can read, apply it and delete it, all in one command:
```bash
cd ../repo-purge-20260118 || exit 1
REPL_DIR=$(mktemp -d)
cat > "$REPL_DIR/replacements.txt" <<'EOF'
sk-abc123def456ghi789jkl012mno345pqr678==>[REDACTED_API_KEY]
hunter2==>[REDACTED_PASSWORD]
mongodb://user:pass@host:27017/db==>mongodb://[REDACTED]@host:27017/db
EOF
git-filter-repo --replace-text "$REPL_DIR/replacements.txt" --replace-message "$REPL_DIR/replacements.txt"; rm -rf "$REPL_DIR"
```

### Step 9: Verify Purge

```bash
cd ../repo-purge-20260118 || exit 1

# Search every object for each secret, in full as in the replacements file
git cat-file --batch --batch-all-objects --buffer | LC_ALL=C grep -aoF -e 'sk-abc123def456ghi789jkl012mno345pqr678' -e 'hunter2' -e 'mongodb://user:pass@host:27017/db'

# Files
git log --all --full-history --oneline -- certs/server.key config/.env
```

Both must print nothing, not even an error; neither sees inside compressed, encoded or UTF-16 files. Then scan this clone as in Step 2, in a new report, and take anything found back to Step 8.

### Step 10: Post-Purge Instructions

```
╔══════════════════════════════════════════════════════════════════╗
║                     ✓ HISTORY REWRITTEN                          ║
╚══════════════════════════════════════════════════════════════════╝

Purged from history:
  ✓ certs/server.key
  ✓ config/.env
  ✓ 2 secret patterns scrubbed

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

⚠️  REQUIRED NEXT STEPS:

1. ROTATE ALL EXPOSED CREDENTIALS
   The secrets were public. Assume they are compromised.
   - [ ] Rotate API key sk-abc123...
   - [ ] Change password for database

2. FORCE PUSH TO REMOTE
   On a repository with the git-workflow rulesets, the push is
   rejected (GH013): an admin disables the rulesets first and
   re-enables them straight after, as profiles/git-workflow/setup.md
   ("Coverage") in sgbett/dotfiles-claude describes.

   URL=$(git -C <old checkout> remote get-url origin) &&
     cd ../repo-purge-20260118 &&
     git push --atomic $(git -C ../repo-backup-20260118 for-each-ref \
         --format='--force-with-lease=%(refname):%(objectname)' \
         refs/heads refs/tags refs/notes) \
       "$URL" 'refs/heads/*' 'refs/tags/*' 'refs/notes/*' &&
     git ls-remote --refs "$URL" | grep -vE '[[:space:]]refs/(pull|merge-requests)/' |
       grep -vxFf <(git ls-remote --refs .)

   "stale info" means somebody has pushed since the backup and nothing
   was replaced: delete both clones and start again from Step 2.

   Each ref printed after the push still has the old history; none means
   done. If the backup has it at that hash and the purge clone lacks it,
   delete it:

   git push --force-with-lease=<ref>:<hash> "$URL" :<ref>

   Any other is new work: rebase it onto the new history and force-push.

3. ASK GITHUB SUPPORT TO REMOVE THE OLD COMMITS
   Pull requests and cached pages still show them.

4. NOTIFY COLLABORATORS AND FORK OWNERS
   Everyone must save unpushed work as patches, delete their clone or
   fork and make a new one: a push from an old one puts the secrets back.

5. DELETE YOUR OLD COPIES, WHICH STILL HOLD THE SECRETS
   Once everything works, copy out, as plain files, what only
   the old checkout and its worktrees have (.env, security/, unpushed
   tags, Step 1's list and anything since). Never push or fetch from it.
   Then re-clone, and delete (with no remote, keep the purge clone and
   .git/lfs, less purged files' objects):

   rm -rf <old checkout> <its worktrees> \
     ../repo-backup-20260118 ../repo-purge-20260118

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Report saved: security/YYYYMMDD-purge.md
```

### Step 11: Generate Report

Write to `security/YYYYMMDD-purge.md`:

```markdown
# Security Purge Report

**Repository:** <repo-name>
**Date:** YYYY-MM-DD HH:MM
**Operation:** Git history rewrite

## Items Purged

### Files Removed from History

| File | Originally Added | Commits Affected |
|------|------------------|------------------|
| certs/server.key | abc1234 | 15 |
| config/.env | def5678 | 42 |

### Patterns Scrubbed

| Pattern | Replacement | Occurrences |
|---------|-------------|-------------|
| sk-abc123... | [REDACTED_API_KEY] | 3 |
| Database password | [REDACTED_PASSWORD] | 2 |

## Statistics

- Commits rewritten: 847
- Branches affected: 5
- Tags affected: 12

## Backup

Location: `../repo-backup-20260118`

## Required Actions

- [ ] Rotate all exposed credentials
- [ ] Force push to remote
- [ ] Ask GitHub Support to remove the old commits
- [ ] Notify collaborators and fork owners
- [ ] Delete the old checkout, its worktrees and both clones after verification
```

## Error Handling

| Error | Resolution |
|-------|------------|
| Not a git repository | Abort with message |
| Protected branch on remote | Warn about force push restrictions |
| Push needs undoing | Only before anyone pushes again, as it restores the secrets: Step 10's push with the two clones swapped |

## Safety Notes

- This skill will **NEVER** force push: Step 10's commands are for the user to run
