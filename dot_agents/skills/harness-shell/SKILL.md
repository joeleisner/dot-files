---
name: harness-shell
description: Use when writing or editing shell scripts, shell init files, environment variables, PATH setup, or dotfiles on this machine — explains the chezmoi harness's POSIX bashrc.d layout, Brew vs. Mise boundary, XDG paths, Stow overlays, and cross-platform rules
---

# Machine Shell & Dotfiles Harness Conventions

This machine is configured with Joel's chezmoi dotfiles harness (`~/.local/share/chezmoi`).

## Ownership & Editing Boundary

- **Never edit harness-managed files directly in `~`.** Edit the chezmoi source (`~/.local/share/chezmoi`) and apply, or place personal/work additions in a separate overlay.
- **Homebrew = global/system CLI tools.** **Mise = per-project runtimes** (`mise.toml` in each repo). Mise's global config is intentionally left untracked.
- **GNU Stow overlays:** Personal or work dotfiles live in external Stow packages linked with `stow --no-folding` so individual files are symlinked without replacing harness-owned directories.

## Shell Init Layout (`bashrc.d` & `zshrc.d`)

- Shared shell fragments live in `~/.config/bash/bashrc.d/` and are sourced in numeric order (`00-env`, `05-brew`, `07-history`, `10-path`, `20-utils`, `25-bling`, `90-linux`, `95-ssh`, `97-zoxide`).
- Zsh loads the shared fragments via relative symlinks in `~/.config/zsh/zshrc.d/` (with zsh-only files like `07-history` and `90-zsh`).
- **Write `bashrc.d` files as POSIX `sh`** (no unguarded `[[ ]]`, `declare`, or `&>`) so they run identically in both bash and zsh.
- `shellcheck` is installed by the harness. Lint `bashrc.d` files with `shellcheck -s sh` (they must stay POSIX) and bash scripts with plain `shellcheck`.
- To extend or override behavior, drop a numerically prefixed file into `~/.config/bash/bashrc.d/` (e.g. `01-env` to set `ZOXIDE_CMD` before `97-zoxide`, or `50-work` after `00-env`).
- In non-interactive shells (including agent shells), `cd` stays the plain builtin even when `ZOXIDE_CMD=cd` is set, so typos fail rather than jumping silently.

## Cross-Platform & XDG Conventions

- Harness supports **macOS** (zsh, BSD userland — no GNU-only `sed -i` / `date` flags), **Linux/Fedora** (bash, `~` symlinked to `/var/home/<user>`), and **WSL**.
- Never hardcode home paths or Homebrew prefixes; always use `$HOME` and `$(brew --prefix)`.
- XDG base directories are exported in `00-env` (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`), with `CARGO_HOME`, `GOPATH`, `GOCACHE`, `GOMODCACHE`, `NPM_CONFIG_USERCONFIG`, and `LESSHISTFILE` routed under XDG.
- Default `EDITOR` and `VISUAL` are `hx` (Helix), set unconditionally in `00-env`.
