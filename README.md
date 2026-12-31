# Claude Code Configuration

Personal configuration for [Claude Code](https://claude.ai/code), laid out as the `~/.claude` folder it is cloned to. Read it and borrow from it; it isn't packaged for anyone else to install.

## Contents

- `settings.json` - Permissions, model and other settings
- `profiles/` - Shareable practice bundles: `git-workflow.md`, `work-organisation.md` and `fork-and-pull.md`, imported by `CLAUDE.md`; `open-university.md`, imported by OU study projects; `profiles/git-workflow/` holds the git profile's enforcement assets (ruleset templates, setup runbook)
- `agents/` - Sub-agent definitions (`white-hat`, `technical-analyst`)
- `mcp/` - Custom MCP servers
  - `ruby-fetch/` - Ruby-based web fetch server
- `commands/` - Custom slash commands
  - `project/` - `/project:create`
  - Standalone: `/transcript`, `/dotfiles-setup`, `/deslop`, `/config-cleaner`
- `vendor/` - Vendored repos (gitignored)
  - `ai-software-architect/` - [bettison-org/ai-software-architect](https://github.com/bettison-org/ai-software-architect), a fork of [codenamev/ai-software-architect](https://github.com/codenamev/ai-software-architect), pinned by `scripts/vendor-setup.sh` (to review and bump the pin, see [SETUP.md](SETUP.md#reviewing-and-bumping-the-pin))
- `skills/` - User-level skills (symlinked from `vendor/` where noted)
  - Architecture skills → ai-software-architect (`/setup-architect`, `/architecture-review`, `/specialist-review`, etc.)
  - Custom skills: `/new-project-rails`, `/repo-security-*`, etc.
- `playbooks/` - Formalised procedures
- `docs/` - Reference guides and design records
- `scripts/` - The vendor setup, the settings filter and the commit hook
- `security/` - Where `/repo-security-scan` writes its reports (gitignored)

## What Claude Code Auto-Loads

When starting a session in **any project**, Claude Code automatically injects:

| File | Behaviour |
|------|-----------|
| `CLAUDE.md` | Always loaded into context |
| `rules/*.md` | Always loaded (if directory exists) |
| `settings.json` | Applied as configuration |

Everything else requires explicit action:

| File/Folder | Requires |
|-------------|----------|
| `NEW-PROJECT-RAILS.md` | Read tool or `@` import |
| `playbooks/*.md` | Read tool or `@` import |
| `skills/` | Invoke with `/skill-name` |
| `commands/` | Invoke with `/command-name` |

**Tip**: Reference files in `CLAUDE.md` (e.g., "Follow `~/.claude/NEW-PROJECT-RAILS.md`") without importing them. They'll only be read when needed, keeping context lean.

## Setup

Clone it to `~/.claude`, then run `/dotfiles-setup` for what the clone can't carry. See **[SETUP.md](SETUP.md)**.

## What's NOT Tracked

See `.gitignore` for full list. Key exclusions:
- `history.jsonl` - conversation history
- `projects/` - per-project memory
- `debug/`, `todos/`, `plans/` - ephemeral session data (working memory)

**Note**: `plans/` is working memory (gitignored), while `playbooks/` is tracked. See `playbooks/workflow-guide.md` for the plan lifecycle.

## Attribution

This project incorporates work from:

- **[ai-software-architect](https://github.com/codenamev/ai-software-architect)** by codenamev, the original work (vendored here from the fork [bettison-org/ai-software-architect](https://github.com/bettison-org/ai-software-architect)) — Architecture review skills, ADR creation, specialist reviews

## Reference Documentation

The `docs/` folder contains reference guides:

- `safari-hide-google-ai.md` - Hiding Google's AI Overview with a Safari user style sheet
- `spotlight.md` - macOS Spotlight re-indexing commands
- `terminal-basics.md` - Terminal fundamentals
- `wsl-git.md` - Git configuration for WSL
