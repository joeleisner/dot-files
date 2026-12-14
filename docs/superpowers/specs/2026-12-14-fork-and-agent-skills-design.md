# `fork`, Repo-Local Agent Setup, and Installed Harness Skills — Design

Date: 2026-12-14

## Intent

This dotfiles repo is Joel's machine-level harness for development and AI work across macOS, Linux, and WSL. He wants to expand it in four coordinated ways while preserving its core boundary—system-level conventions live here, while project/dev tooling (like mise tasks or personal overlays) stays outside:

1. **`fork <src> <dest>`** — bootstrap a new project cleanly from any local starter/template repo without copying build artifacts or git history, sharing project-resolution logic with `proj`.
2. **In-repo `AGENTS.md` + vendored skills** — make maintaining this repo consistent and agent-agnostic by keeping `AGENTS.md`, a `CLAUDE.md` symlink, vendored `superpowers` skills, and lightweight repo-maintenance guidance inside the repo (excluded from deployed dotfiles).
3. **Chezmoi-installed global harness skills** — ship lightweight, modular skills onto every machine so any agent immediately understands how this environment is shaped (shell conventions, SSH/1Password setup, workspace tools).
4. **Verification check script + README updates** — add a repo-only check script (POSIX compliance, bash syntax/lint, symlink integrity) and document `fork` and the installed skills in `README.md`.

## Goals

- **`fork <src> <dest>`**
  - Resolves `<src>` via a shared helper sourced by both `proj` and `fork`, supporting directory paths, herdr workspace/space labels (TUI and GUI), and zoxide queries.
  - Resolution precedence for `fork` (our call): local directory path first (`[[ -d "$src" ]]`), then herdr workspace/space label (checking `${PROJ_UI:-tui}` first, falling back to the other backend if running, never starting a server/app just to resolve), then `zoxide query`. (`proj` keeps its existing precedence: workspace label first under `-s`/`-g`/`-t`, no herdr lookup without flags.)
  - Treats `<dest>` strictly as a new path (relative to `cwd` or explicit); refuses if `<dest>` already exists and is non-empty.
  - Exports git-tracked files from `<src>` via `git archive HEAD` into `<dest>`, then runs `git init` in `<dest>` (no remotes, no template history, no automatic commit).
  - Warns (without blocking) if `<src>` has uncommitted changes that `git archive HEAD` excludes.
  - Warns (without blocking) if `<src>` is not a git repo or has no commits yet, falling back to copying the directory minus `.git` and running `git init`.
  - Registers `<dest>` with `zoxide add` (when `zoxide` is installed) and exits cleanly.
- **In-repo agent maintenance setup (not deployed)**
  - `AGENTS.md` at repo root with `CLAUDE.md` symlinked to `AGENTS.md`.
  - `.agents/skills/` containing vendored `superpowers` skills (copied directly into the repo so Joel owns and can customize them without relying on a global plugin) plus one lightweight `maintaining-chezmoi` skill (chezmoi templates, symlink checks, `chezmoi diff`, POSIX/cross-platform rules).
  - `.claude/skills` symlinked to `../.agents/skills`.
  - Repo-only non-dot paths (`AGENTS.md`, `CLAUDE.md`, `scripts`) listed in `.chezmoiignore`. Literal dot-prefixed repo directories (`.agents/`, `.claude/`) are intentionally *not* listed in `.chezmoiignore`: chezmoi already ignores literal dot-prefixed entries in the source tree (like `.vscode/` and `.superpowers/`), whereas listing `.agents` or `.claude` in `.chezmoiignore` (which matches target paths) would block `dot_agents/` and `dot_claude/` from deploying.
- **Chezmoi-installed global harness skills (deployed)**
  - Three focused, modular skills installed via chezmoi:
    - `harness-shell`: POSIX `bashrc.d` + zsh relative symlink pattern, numeric ordering, Brew (system) vs. Mise (project) boundary, XDG paths, GNU Stow `--no-folding`, macOS/Linux/WSL portability.
    - `harness-ssh`: `~/.ssh/config.d/` ordering (`< 99-defaults.conf`), `~/.1password/agent.sock`, 1Password commit signing, `ProxyJump` vs. `ForwardAgent`, disabled git SSH multiplexing.
    - `harness-workspace`: how `proj`, `fork`, `herdr`, `zoxide`, and `hx` work together.
  - Deployed canonically to `~/.agents/skills/<skill>/SKILL.md`, with individual relative symlinks in `~/.claude/skills/<skill>` and `~/.gemini/skills/<skill>` so existing user skills/plugins in those directories are never disturbed.
- **Check script & docs**
  - A repo-only check script (e.g., `scripts/check.sh`, excluded via `.chezmoiignore`) that verifies POSIX syntax (`sh -n`, and `shellcheck` if installed) on `bashrc.d`, bash syntax/lint on `dot_local/bin/*` and `dot_local/lib/*`, and symlink/ignore sanity.
  - `README.md` updated to cover everything the repo provides, including `fork`, the installed harness skills, and repo check/maintenance conventions.

## Non-Goals / Anti-Goals

- **No global or root-level `mise.toml` tasks** mirroring `proj`/`fork`: mise is for project-level development, while this repo owns machine-level conventions.
- **No automatic initial commit** in `fork`: commits are 1Password-signed and would trigger unexpected prompts before the user renames modules/packages.
- **No `<dest>` lookup via zoxide or herdr** in `fork`: prevents accidentally overwriting or dumping files into an existing tracked project.
- **No ADR skill** in the repo.
- **Never clobber existing agent directories** (`~/.claude/skills/`, `~/.gemini/skills/`): deploy individual skill symlinks rather than replacing parent directories.
- **No hardcoded home paths or brew prefixes** anywhere in deployed files or symlinks (relative symlinks, `$HOME`, `$(brew --prefix)`).

## Constraints

- Cross-platform: must work on macOS (BSD userland, zsh), Linux (Fedora, bash, `~` symlinked to `/var/home/joel`), and WSL.
- `proj`, `fork`, and their shared helper are bash scripts (`#!/usr/bin/env bash`) that work under both bash and zsh sessions.
- `bashrc.d` files remain POSIX-leaning and run cleanly in both bash and zsh (zsh loads them via relative symlinks in `zshrc.d`). Note: `97-zoxide` uses bash-guarded constructs (`[ -n "$BASH_VERSION" ]` / `[[ $- == *i* ]]`), so the check script must account for existing guarded bashisms without false failures or tightening them unintentionally.
- Chezmoi naming conventions: `dot_agents/`, `dot_claude/`, `dot_gemini/`, `dot_local/lib/`, `dot_local/bin/executable_fork`, and `symlink_<name>` files with relative targets.

## Approaches Considered

### 1. `fork` copy & git strategy
- **Option A (Picked): `git archive HEAD` + fresh `git init`** — excludes build artifacts, `node_modules`, `.env`, and template history; warns on dirty working tree; falls back with a warning on non-git/unborn repos. Best fit for bootstrapping clean projects with "guide, don't block" UX.
- **Option B: `git clone` + remove `origin`** — preserves template commit history, which adds noise to a new project.
- **Option C: Working-tree copy minus `.git`** — risks leaking untracked build junk or secrets into the new repo.

### 2. `fork` post-creation behavior
- **Option A (Picked): `zoxide add` and exit cleanly** — keeps `fork` single-purpose and composable (`fork go-monorepo my-app && proj -s my-app`), matching `proj`'s Unix-style design.
- **Option B: Add `-s`/`-g`/`-p` flags to launch `proj`** — couples `fork`'s CLI to `proj` unnecessarily.

### 3. Global harness skills deployment
- **Option A (Picked): Canonical `~/.agents/skills/<skill>/SKILL.md` + individual relative symlinks in `~/.claude/skills/` and `~/.gemini/skills/`** — agent-agnostic single source of truth, works out of the box across Claude Code, Antigravity/Gemini, and `.agents`-aware tools without clobbering existing skills.
- **Option B: Deploy only to `~/.agents/skills/`** — simpler, but requires manual wiring on each machine for agents that don't read `~/.agents/skills/`.

## Left to the Builder

- Exact location and function signatures of the shared resolution helper (e.g., `dot_local/lib/dot-files/resolve-project.sh`), and how `proj` is refactored to source it without regressing existing `proj` behavior (including `PROJ_UI` and workspace-name-wins-over-dir precedence).
- Exact implementation of herdr TUI/GUI workspace-name-to-directory resolution in the shared helper (gracefully handling herdr not installed or not running).
- Exact non-git fallback copy implementation (portable across GNU and BSD `cp`/`tar`, excluding `.git` and preserving permissions).
- Exact set of vendored `superpowers` skills copied from the installed plugin directory and any light cleanup needed so paths are self-contained inside `.agents/skills/`.
- Exact checks and exit codes in `scripts/check.sh` (including handling `shellcheck` being optional vs. present, and handling bash-guarded lines in `97-zoxide`).
- Exact wording and structure of `AGENTS.md`, `maintaining-chezmoi/SKILL.md`, and the three `harness-*` skills.
