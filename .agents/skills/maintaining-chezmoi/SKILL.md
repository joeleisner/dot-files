---
name: maintaining-chezmoi
description: Use when adding, editing, or validating files, templates, symlinks, or ignore rules in this chezmoi dotfiles repository
---

# Maintaining This Chezmoi Harness

Use this checklist whenever modifying files in this repository.

## Chezmoi Naming & Ignore Rules

- `dot_<name>` deploys to `~/.<name>`; `private_` sets `0600`/`0700`; `executable_` sets `+x`; `.tmpl` renders as a Go template; `symlink_<name>` creates a symlink whose target is the file's contents.
- **Critical `.chezmoiignore` trap:** `.chezmoiignore` matches *deployed target paths*, not source paths.
  - Non-dot repo-only paths (`AGENTS.md`, `CLAUDE.md`, `README.md`, `docs`, `scripts`) belong in `.chezmoiignore`.
  - Literal dot-prefixed repo directories (`.agents/`, `.claude/`, `.vscode/`, `.superpowers/`) are already ignored by chezmoi by default. **Never** add `.agents` or `.claude` to `.chezmoiignore`, or `dot_agents/` and `dot_claude/` will stop deploying.

## Adding or Editing Shell Config

1. Place shared shell logic in `dot_config/bash/bashrc.d/<NN>-<name>` using POSIX `sh` syntax (no unguarded `[[ ]]`, `declare`, or `&>`).
2. Add a matching relative symlink in `dot_config/zsh/zshrc.d/symlink_<NN>-<name>` containing `../../bash/bashrc.d/<NN>-<name>` (unless the file is explicitly bash-only like `90-linux`).
3. Never hardcode `$HOME` expansions or Homebrew prefixes.

## Adding or Editing Global Agent Skills

1. Place canonical skill directories in `dot_agents/skills/<skill-name>/SKILL.md`.
2. Add matching individual relative symlinks:
   - `dot_claude/skills/symlink_<skill-name>` → `../../.agents/skills/<skill-name>`
   - `dot_gemini/skills/symlink_<skill-name>` → `../../.agents/skills/<skill-name>`
3. Never manage `~/.claude/skills` or `~/.gemini/skills` as a single symlink; individual symlinks preserve user-installed skills/plugins.

## Verification Before Completion

Always run both:

```bash
bash scripts/check.sh   # or: mise exec shellcheck@latest -- bash scripts/check.sh
chezmoi managed | head -n 50
chezmoi diff
```

Confirm:
- `scripts/check.sh` exits 0 (POSIX `sh -n`, `shellcheck`, bash syntax, symlink targets, `.chezmoiignore`, and unit tests).
- Newly added deployable files appear in `chezmoi managed`.
- Repo-only files (`AGENTS.md`, `CLAUDE.md`, `scripts/`, `.agents/`, `.claude/`) do **not** appear in `chezmoi managed`.
