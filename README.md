# Joel's Dot Files

My minimal, XDG-compliant, shell-impartial dot files + setup.

## Requirements

- `curl` and `git` for Homebrew install
- The 1Password desktop app + CLI tool (used only for the SSH agent and git commit signing)

## Features

1. Works w/ Bash or ZSH
2. Homebrew install
3. Global CLI tools via Homebrew, and per-project runtimes via mise (its global config is left untracked)
4. Terminal bling
5. WSL support
6. 1Password-powered SSH agent and git commit signing
7. Sensible SSH defaults, with `config.d` and `bashrc.d` as extension points
8. Terminal workspace: Helix, `proj` for herdr, and `fork` for bootstrapping new projects (see below)
9. Built-in agent skills (`harness-shell`, `harness-ssh`, `harness-workspace`) deployed automatically so coding agents understand the machine's conventions out of the box

## Installation

During initial setup, the following will be ran:

1. Check for required dependencies
2. Install Homebrew
3. Install packages (for shell bling and web development)
4. Install overrides (for dev-critical packages)

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply https://github.com/joeleisner/dot-files.git
```

*On WSL, a script to automatically set up the 1Password SSH agent relay will run. Git commit signing needs the 1Password CLI, so run `chezmoi apply` again afterwards to complete the setup.*

Every `chezmoi apply` also checks the 1Password SSH agent socket (`~/.1password/agent.sock`) and repairs it where it can (a symlink on macOS, the relay service on WSL), printing a specific warning if it can't.

## Terminal workspace

Helix (`hx`, the default `EDITOR`), jq and fzf (needed by zoxide's `zi`) are installed with the packages. herdr, a terminal multiplexer for coding agents, isn't: install either the terminal app (`brew install herdr`) or the desktop app, whichever you prefer. `proj` runs Claude Code by default, which isn't installed automatically: install it with Claude's native installer (`curl -fsSL https://claude.ai/install.sh | bash`). `proj` ties them to your projects:

```sh
proj myapp       # cd to the project and run the agent there (resumes its last conversation, or starts one in a new project)
proj -s myapp    # create or focus myapp's herdr workspace: tabs agent, edit (hx), shell
proj -g myapp    # the same in the Herdr desktop app (a "space" there)
proj -s -d myapp # same, but create it in the background without focusing it
```

`myapp` is a directory or a name zoxide knows; leave it off to use the current directory. With `-s` it can also be the name of an existing herdr workspace (checked first), so a renamed workspace still opens. `proj -s` needs herdr and jq; `proj -g` needs the Herdr app (it opens it if needed) and jq. Set `PROJ_UI=gui` to make `-s` use the app, and use `-t` (`-s` that always means the terminal herdr) to override it. Spaces you made by hand open by name, but only ones `proj` made match by directory. Workspaces survive detaching, but not a reboot, and nothing starts on its own.

### herdr cheat sheet

The prefix is herdr's default, `Ctrl-b`. Press it, release, then:

| Keys | Does |
| --- | --- |
| `q` | Detach (everything keeps running) |
| `c` | New tab |
| `1`–`9` / `n` / `p` | Go to tab / next tab / previous tab |
| `w` | Pick a workspace |
| `?` | List every key binding |

From a shell, `herdr` reattaches and `herdr server stop` stops everything. In Helix, `:tutor` is a built-in walkthrough.

### Bootstrapping projects with `fork`

`fork <src> <dest>` creates a clean new project at `<dest>` from an existing local project `<src>`:

```sh
fork go-monorepo my-service       # create ./my-service from a local dir, herdr workspace/space, or zoxide match
fork ~/templates/api ~/work/api2  # explicit paths also work
```

- `<src>` resolves in order: local directory path → herdr workspace/space label (checking `PROJ_UI` first, falling back to the other backend if running, without starting herdr) → zoxide query. Both `proj` and `fork` share this resolution helper (`~/.local/lib/dot-files/resolve-project.sh`).
- `<dest>` is always treated as a new path and is refused if it already exists and is non-empty.
- Exports committed files via `git archive HEAD`, so anything untracked or gitignored (`node_modules`, `.env`, build output) and the template's history stay behind. It then runs a fresh `git init` with no remotes and no automatic commit, and registers `<dest>` with `zoxide add`.
- Warns without blocking if `<src>` has uncommitted changes, or if `<src>` isn't a git repo with commits. In that case it copies files instead, skipping `.git`, `node_modules`, `.venv`, `__pycache__`, `.DS_Store` and `.env`/`.env.*` files (`.env.example`, `.env.sample`, `.env.template` and `.env.dist` are kept).
- If the copy fails, `<dest>` is removed (or emptied, if it already existed) so you can retry.

## Installed agent skills

`chezmoi apply` installs three modular skills describing this machine's conventions so coding agents know how your environment works without repeating it in prompts:

- `harness-shell` — POSIX `bashrc.d` + zsh symlinks, Brew vs. Mise boundary, XDG paths, Stow `--no-folding`, and cross-platform macOS/Linux/WSL rules
- `harness-ssh` — `~/.ssh/config.d/` ordering (`< 99-defaults.conf`), `~/.1password/agent.sock`, 1Password commit signing, and SSH tips
- `harness-workspace` — `proj`, `fork`, `herdr`, `zoxide`, and Helix

Canonical files live in `~/.agents/skills/`, with individual relative symlinks in `~/.claude/skills/` and `~/.gemini/skills/` so existing user skills and plugins are never disturbed.

## Maintaining this repo

Run `bash scripts/check.sh` before committing changes to verify POSIX syntax (`sh -n`) and `shellcheck` on `bashrc.d`, bash syntax and `shellcheck` on `dot_local/bin/*`, `dot_local/lib/dot-files/*`, and `scripts/*.sh`, relative symlink integrity, `.chezmoiignore` sanity, and unit tests for `proj`/`fork`. It fails if `shellcheck` isn't installed: run it as `mise exec shellcheck@latest -- bash scripts/check.sh`, or set `SKIP_SHELLCHECK=1` to skip those checks. Repo-only files (`AGENTS.md`, `CLAUDE.md`, `scripts/`, `docs/`, `.agents/`, `.claude/`) are excluded from deployed dotfiles.

## Extending

This repo only tracks what the harness itself needs. Add your own config by dropping files into:

- `~/.config/bash/bashrc.d/`: sourced in order by name, so use a numeric prefix (`50-work`)
- `~/.ssh/config.d/`: pulled in by `Include config.d/*` at the top of `~/.ssh/config`

**SSH ordering matters.** ssh uses the first value it finds for each option, and the harness's `99-defaults.conf` (the `Host *` defaults) is last. Name your own files with a prefix **lower than 99** (e.g. `50-work.conf`). A file like `work.conf` sorts after `99-` and loses to the defaults.

### Overrides

Set these in a `bashrc.d` file that sorts before the file that reads them (e.g. `01-env`):

- `ZOXIDE_CMD`: the command zoxide defines. Defaults to `z`; `ZOXIDE_CMD=cd` makes `cd` smart instead (and `z` is no longer defined). Note that `cd -P`/`cd -L` don't work with it, and a mistyped directory jumps to a frequent match instead of failing. In non-interactive shells (agent shells such as Claude Code, scripts that source your config) `cd` stays the plain builtin, so a typo fails instead of jumping and zoxide's prompt-hook check never warns.
- `EDITOR`/`VISUAL`: set to `hx` unconditionally, because distros pre-set `EDITOR` (Fedora sets nano) so a "keep any existing value" guard never fires. Export your own in a file that sorts after `00-env` (e.g. `50-editor`) to change them.
- `PROJ_UI`: `tui` (default) or `gui`: which herdr `proj -s` uses. `-g` and `-t` each imply `-s` and override it per run.
- `PROJ_AGENT`: (must be `export`ed, since `proj` is a separate process) the command `proj` runs as the agent, in light mode and in the session's `agent` window. Defaults to `claude --continue || claude` (resume the last conversation, or start a fresh one in a new project).

### Linking external projects

[GNU Stow](https://www.gnu.org/software/stow/) (`brew install stow`) is a good way to link your own dotfiles in alongside this setup. Use `--no-folding` so Stow links individual files instead of replacing a directory with one symlink, which would collide with the files the harness owns:

```sh
stow --no-folding -d ~/projects -t ~ work-servers   # e.g. ~/projects/work-servers/.ssh/config.d/50-work.conf
```

ssh ignores config files that are group- or world-writable, so keep stowed ssh files at mode `0600` or `0644`.

### SSH tips

- `ForwardAgent` is off by default. Enable it per host, and only for trusted hosts where you run `git` or `ssh` from the host itself. For bastions, prefer `ProxyJump`.
- Git-over-ssh never uses connection multiplexing (`core.sshCommand` in the git config), so it won't fight with `ControlMaster` sockets.
- If you see "Too many authentication failures" with the 1Password agent, add `IdentitiesOnly yes` plus an `IdentityFile` pointing at the public key to that host. It isn't a global default because it would stop hosts without an `IdentityFile` from authenticating.
