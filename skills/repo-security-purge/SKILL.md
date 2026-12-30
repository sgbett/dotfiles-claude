---
name: repo-security-purge
description: Rewrites git history to permanently remove sensitive data. DESTRUCTIVE OPERATION - rewrites commit history. Use when user asks to "purge secrets from history", "remove sensitive data from git history", "clean git history", or "/repo-security-purge". Requires explicit confirmation.
allowed-tools: Bash,Read,Write,Glob,Grep,AskUserQuestion
---

# Repository Security Purge

Permanently removes sensitive data from git history using `git-filter-repo`. This is a **DESTRUCTIVE** operation that rewrites commit history.

## Prerequisites

### git-filter-repo

Check if installed:
```bash
git-filter-repo --version
```

If not installed:
```bash
# macOS
brew install git-filter-repo

# pip
pip install git-filter-repo

# Linux
apt install git-filter-repo  # or package manager equivalent
```

### Fresh Clone

`git-filter-repo` refuses anything but a fresh clone, because force-pushing a checkout that is behind the remote wipes other people's commits. Step 7 makes the clone. If it refuses, you're in the wrong directory: never add `--force`.

## Workflow

### Step 1: Verify Prerequisites

```bash
# Check git-filter-repo is installed
git-filter-repo --version

# Check we're in a git repo
git rev-parse --is-inside-work-tree

# Check for uncommitted, stashed or unpushed work, here and in other worktrees
git worktree list
git status --porcelain
git stash list
git fetch --prune origin && git log --oneline HEAD --branches --not --remotes=origin
```

**If any exists:** Stop and ask user to commit and push it first, leaving out `security/`, since the purge works on a fresh clone of the remote. Check those commits for secrets before they do: one the remote hasn't seen is rewritten locally, never pushed.

**If git-filter-repo not installed:** Provide installation instructions and stop.

### Step 2: Get Security Scan with History

Use today's report if it covers history ("History scanned: Yes"); otherwise tell the user, run `/repo-security-scan --history` and read its report:

```bash
ls -t security/*-scan.md 2>/dev/null | head -1
```

### Step 3: Parse Scan Report for History Items

Build the purge list from the items the report marks as history: files, secret patterns, and the commits that introduced them.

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

Display prominent warning:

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
║    • All branches and tags                                       ║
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

If user types anything else, abort:
```
Aborted. No changes made.

To clean secrets without rewriting history, use /repo-security-clean instead.
```

### Step 7: Create Backup and Purge Clone

From the top of the checkout, mirror the remote, check the mirror and clone it for the purge, with today's date in both names. A tag or branch is no backup, since `git-filter-repo` rewrites every ref:

```bash
URL=$(git remote get-url origin) &&
  git clone --mirror "$URL" ../repo-backup-20260118 &&
  git -C ../repo-backup-20260118 fsck --connectivity-only &&
  git clone --no-local ../repo-backup-20260118 ../repo-purge-20260118
```

If that fails, stop: nothing has changed yet. A remote with another name takes the place of `origin` throughout. With no remote at all, use `.` as the URL and skip Step 10's push: the purged clone replaces the checkout, so don't delete it.

### Step 8: Execute Purge

Only ever in the purge clone:

#### Remove Files Entirely

```bash
cd ../repo-purge-20260118 || exit 1

# Remove specific files from all history
git-filter-repo --invert-paths --path certs/server.key --path config/.env

# Remove by pattern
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

#### Remove Large Files (bonus)

```bash
cd ../repo-purge-20260118 || exit 1

# Remove files larger than 10MB from history
git-filter-repo --strip-blobs-bigger-than 10M
```

### Step 9: Verify Purge

```bash
cd ../repo-purge-20260118 || exit 1

# Verify secrets are gone
git log -p --text --all | grep -E "(sk-abc123|hunter2)" || echo "✓ Secrets removed"

# Check file is gone from all history
[ -n "$(git log --all --full-history --oneline -- certs/server.key)" ] || echo "✓ File purged"

# Run security scan again, in this clone
# (invoke /repo-security-scan --history)
```

### Step 10: Post-Purge Instructions

```
╔══════════════════════════════════════════════════════════════════╗
║                     ✓ HISTORY REWRITTEN                          ║
╚══════════════════════════════════════════════════════════════════╝

Purged from history:
  ✓ certs/server.key
  ✓ config/.env
  ✓ secrets/credentials.json
  ✓ 2 secret patterns scrubbed

Backup location: ../repo-backup-20260118

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

⚠️  REQUIRED NEXT STEPS:

1. ROTATE ALL EXPOSED CREDENTIALS
   The secrets were public. Assume they are compromised.
   - [ ] Rotate API key sk-abc123...
   - [ ] Change password for database
   - [ ] Revoke and regenerate any tokens

2. FORCE PUSH TO REMOTE
   ⚠️  This will break existing clones and forks!
   On a repository with the git-workflow rulesets, both pushes are
   rejected (GH013): an admin disables the rulesets first and
   re-enables them straight after, as profiles/git-workflow/setup.md
   ("Coverage") in sgbett/dotfiles-claude describes.

   git -C ../repo-purge-20260118 remote add origin \
     "$(git -C <old checkout> remote get-url origin)"

   cd ../repo-purge-20260118 &&
     diff <(git ls-remote --heads --tags origin) \
          <(git ls-remote --heads --tags ../repo-backup-20260118) &&
     git push --force --all origin && git push --force --tags origin &&
     diff <(git ls-remote --heads --tags origin) \
          <(git ls-remote --heads --tags .) && echo "✓ Remote matches"

   A difference with no push: the remote has moved since the backup, so
   delete both clones and start again from Step 7. A difference after
   the push: each branch or tag listed still has the old history, so
   delete it on the remote.

3. ASK GITHUB SUPPORT TO REMOVE THE OLD COMMITS
   Pull requests and cached pages still show them.

4. NOTIFY COLLABORATORS AND FORK OWNERS
   Everyone must delete their clone or fork and make a new one: a push
   from an old one puts the secrets back.

5. DELETE YOUR OLD COPIES, WHICH STILL HOLD THE SECRETS
   After verifying everything works, copy out what only the old checkout
   has (.env, security/, unpushed tags), delete it and re-clone:

   rm -rf ../repo-backup-20260118 ../repo-purge-20260118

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

## ⚠️ Destructive Operation Completed

This report documents a git history rewrite operation.

## Items Purged

### Files Removed from History

| File | Originally Added | Commits Affected |
|------|------------------|------------------|
| certs/server.key | abc1234 | 15 |
| config/.env | def5678 | 42 |
| secrets/credentials.json | ghi9012 | 8 |

### Patterns Scrubbed

| Pattern | Replacement | Occurrences |
|---------|-------------|-------------|
| sk-abc123... | [REDACTED_API_KEY] | 3 |
| hunter2 | [REDACTED_PASSWORD] | 2 |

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
- [ ] Delete the backup and the old checkout after verification
```

## Error Handling

| Error | Resolution |
|-------|------------|
| Not a git repository | Abort with message |
| Protected branch on remote | Warn about force push restrictions |
| Push needs undoing | Only before anyone pushes again, as it restores the secrets; never fetch in the backup: `git -C ../repo-backup-20260118 push --force <URL> 'refs/heads/*:refs/heads/*' 'refs/tags/*:refs/tags/*'` |

## Safety Notes

- This skill will **NEVER** force push: Step 10's commands are for the user to run
