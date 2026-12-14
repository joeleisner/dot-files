---
name: harness-workspace
description: Use when navigating projects, opening herdr workspaces, bootstrapping new projects with fork, or interacting with proj, herdr, zoxide, or Helix on this machine
---

# Machine Terminal Workspace Conventions

This machine uses `proj`, `fork`, `herdr`, `zoxide`, and Helix (`hx`) for project navigation and workspaces, installed via Joel's chezmoi harness (`~/.local/bin/` and `~/.local/lib/dot-files/`).

## `proj` — Open or Focus a Project

- `proj [project]` — `cd` to `[project]` (path, zoxide query, or cwd) and run `$PROJ_AGENT` (defaults to `claude --continue || claude`).
- `proj -s [project]` — create or focus a `herdr` workspace with three tabs: `agent`, `edit` (`hx`), and `shell` (runs `mise tasks` if `mise.toml` or `.mise.toml` exists).
- `proj -g [project]` — same, targeting the Herdr desktop app ("spaces").
- `proj -t [project]` — force terminal `herdr` even when `PROJ_UI=gui`.
- `proj -d` (with `-s`/`-g`/`-t`) — create the workspace without focusing or attaching.
- With `-s`/`-g`/`-t`, an existing herdr workspace/space label wins over a directory path so renamed workspaces still open.

## `fork <src> <dest>` — Bootstrap a New Project

- Resolves `<src>` via the shared helper (`~/.local/lib/dot-files/resolve-project.sh`) in order:
  1. Local directory path
  2. Herdr workspace/space label (checking `${PROJ_UI:-tui}` first, falling back to the other backend if running; never starts herdr)
  3. `zoxide` query
- `<dest>` is always treated as a new path (relative to `cwd` or explicit) and is refused if it already exists and is non-empty.
- Exports committed files from `<src>` via `git archive HEAD` (untracked/gitignored files and template history stay behind) and runs a fresh `git init` with no remotes and **no automatic commit** (avoiding unexpected 1Password signing prompts).
- Warns (without blocking) if `<src>` has uncommitted changes, or if `<src>` is not a git repo with commits. Then it copies files instead, skipping `.git`, `node_modules`, `.venv`, `__pycache__`, `.DS_Store` and `.env`/`.env.*` (keeping `.env.example`, `.env.sample`, `.env.template`, `.env.dist`), and runs `git init`.
- On failure, removes the `<dest>` it created (or empties one that already existed).
- Registers `<dest>` with `zoxide add` so `z` and `proj` find it immediately.

## Editor & Multiplexer

- Default `EDITOR` and `VISUAL` are `hx` (Helix).
- Terminal `herdr` prefix is `Ctrl-b` (`q` detach, `c` new tab, `1`–`9`/`n`/`p` switch tabs, `w` pick workspace, `?` help).
