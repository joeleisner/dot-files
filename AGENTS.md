# Agent Instructions — Dotfiles Harness

This repository is Joel's machine-level dotfiles harness, managed with [chezmoi](https://www.chezmoi.io/). It defines system-wide shell, SSH, Git, and terminal workspace conventions across macOS, Linux (Fedora), and WSL.

## Architectural Boundaries

- **Machine conventions here; project/dev tooling elsewhere.**
  - **Homebrew** manages global/system CLI tools (`.chezmoitemplates/Brewfile-packages`, `Brewfile-overrides`). `run_onchange_before_20_install-packages.tmpl` embeds the Brewfile's hash, so adding a package there installs it on the next `chezmoi apply`.
  - **Mise** manages per-project runtimes (`mise.toml` inside individual projects). Mise's global config is intentionally left untracked, and global/root mise tasks do not belong in this repo.
  - Personal or work-specific overlays live in separate GNU Stow repositories linked with `stow --no-folding`, not in this repo.
- **Edit the chezmoi source, never harness-managed files in `~`.**

## Cross-Platform Requirements

This harness runs on:
- **macOS** (zsh, BSD userland — avoid GNU-only flags in portable scripts)
- **Linux** (Fedora, bash — `~` is a symlink to `/var/home/joel`)
- **WSL** (1Password SSH agent relay via `npiperelay.service` and `op-ssh-sign`)

Rules:
- Never hardcode home paths (`/home/joel`, `/Users/joel`) or Homebrew prefixes (`/opt/homebrew`, `/home/linuxbrew/.linuxbrew`). Use `$HOME`, `$(brew --prefix)`, and relative symlink targets.
- Files in `dot_config/bash/bashrc.d/` are sourced by **both** bash and zsh (via relative `symlink_*` entries in `dot_config/zsh/zshrc.d/`). Write them as POSIX `sh` without unguarded bashisms.
- Scripts in `dot_local/bin/` and `dot_local/lib/dot-files/` are bash (`#!/usr/bin/env bash`) and must work cleanly when invoked from either bash or zsh.

## Repository Layout

- `dot_config/bash/bashrc.d/` — ordered shell init fragments (`00-env` through `97-zoxide`).
- `dot_config/zsh/zshrc.d/` — zsh-specific fragments (`07-history`, `90-zsh`) plus relative `symlink_*` entries pointing into `../../bash/bashrc.d/`.
- `private_dot_ssh/private_config.d/` — SSH config fragments. `99-defaults.conf` must stay last (first-match-wins in OpenSSH).
- `dot_local/bin/` & `dot_local/lib/dot-files/` — `proj`, `fork`, shared `resolve-project.sh`, and small helpers.
- `dot_agents/skills/` — canonical global harness skills deployed to `~/.agents/skills/`, individually symlinked into `~/.claude/skills/` (`dot_claude/skills/`) and `~/.gemini/skills/` (`dot_gemini/skills/`). Never replace or fold the parent `~/.claude/skills/` or `~/.gemini/skills/` directories.
- **Repo-only files (not deployed):**
  - `AGENTS.md`, `CLAUDE.md` (symlink → `AGENTS.md`), `README.md`, `docs/`, `scripts/` — excluded via `.chezmoiignore`.
  - `.agents/`, `.claude/`, `.superpowers/`, `.vscode/` — literal dot-prefixed source directories are ignored by chezmoi automatically. **Do not** add `.agents` or `.claude` to `.chezmoiignore`: `.chezmoiignore` matches target paths and would block `dot_agents/` and `dot_claude/` from deploying.

## Skills & Workflow

- Vendored workflow skills (Superpowers) and the repo-specific `maintaining-chezmoi` skill live in `.agents/skills/` (symlinked from `.claude/skills`). Prefer these in-repo skills when planning, debugging, or modifying this repository.

## Git & Verification

- Use SSH remotes (`git@github.com:<owner>/<repo>.git`).
- Commits are signed via 1Password. Never pass `--no-gpg-sign` or disable signing in git config.
- Never add AI co-author trailers or tool attribution to commits, PRs, or issues.
- Before claiming work is complete, run:
  1. `bash scripts/check.sh` (POSIX `sh -n`, `shellcheck`, bash syntax, symlink integrity, `.chezmoiignore` sanity, unit tests). `shellcheck` comes from the harness Brewfile.
  2. `chezmoi managed` / `chezmoi diff` to verify deployed targets and exclusions.
