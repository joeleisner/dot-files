# `fork`, Repo-Local Agent Setup, and Installed Harness Skills Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `fork <src> <dest>` with a shared project-resolution helper, repo-local `AGENTS.md` + vendored `superpowers` + check script (ignored by chezmoi), chezmoi-installed global harness skills across agents, and updated `README.md` docs.

**Architecture:** Extract directory/herdr/zoxide resolution into `dot_local/lib/dot-files/resolve-project.sh` sourced by both `proj` and `fork`. Keep repo-only maintenance files (`AGENTS.md`, `CLAUDE.md`, `scripts/`, `.agents/`, `.claude/`) out of deployed dotfiles while deploying canonical global skills to `~/.agents/skills/` with individual relative symlinks into `~/.claude/skills/` and `~/.gemini/skills/`.

**Tech Stack:** Bash (scripts/tests), POSIX sh (`bashrc.d`), Chezmoi (templates/symlinks/ignore), `git archive`, `jq`, `herdr` / `herdr-app`, `zoxide`, `shellcheck`.

**Spec:** `docs/superpowers/specs/2026-12-14-fork-and-agent-skills-design.md`

## Global Constraints

- Cross-platform: must work on macOS (BSD userland, zsh), Linux (Fedora, bash, `~` symlinked to `/var/home/joel`), and WSL.
- No hardcoded home paths or brew prefixes anywhere in deployed files or symlinks (use `$HOME`, `$(brew --prefix)`, and relative symlink targets).
- `proj`, `fork`, and their shared helper are bash scripts (`#!/usr/bin/env bash`) usable from both bash and zsh.
- `bashrc.d` files remain POSIX-leaning and run cleanly in both bash and zsh.
- Never clobber existing `~/.claude/skills/` or `~/.gemini/skills/` directories: deploy individual skill symlinks only.
- `.chezmoiignore` matches target paths: list `AGENTS.md`, `CLAUDE.md`, and `scripts`, and do **not** list `.agents` or `.claude` (literal dot-prefixed source directories are ignored by chezmoi by default; listing them would block `dot_agents/` and `dot_claude/`).
- Commits are signed via 1Password; never pass `--no-gpg-sign` and never add AI co-author trailers.

## Review Focus

1. **`fork` with existing non-empty vs. empty `<dest>`:** Refuses non-empty `<dest>` with non-zero exit without altering `<dest>`; allows non-existent or empty `<dest>`. (Pinned in Task 2.)
2. **`fork` with dirty `<src>` (modified + untracked files):** Prints a warning to stderr, exits 0, and exports only committed `HEAD` files—neither modified content nor untracked files appear in `<dest>`. (Pinned in Task 2.)
3. **`fork` with non-git `<src>` or unborn `HEAD` (0 commits):** Prints a warning to stderr, falls back to copying directory contents excluding `.git`, and runs `git init` in `<dest>`. (Pinned in Task 2.)
4. **Name collision between local directory and herdr workspace label:** `fork <src> <dest>` resolves the local directory first, while `proj -s <name>` continues resolving the herdr workspace label first. (Pinned in Tasks 1 & 2.)
5. **Chezmoi deployment boundary:** `dot_agents/`, `dot_claude/`, `dot_gemini/`, `dot_local/bin/fork`, and `dot_local/lib/dot-files/resolve-project.sh` are all managed by chezmoi, while `AGENTS.md`, `CLAUDE.md`, `scripts/`, `.agents/`, and `.claude/` are not. (Pinned in Task 5 & Task 6.)

---

### Task 1: Shared Project-Resolution Helper & `proj` Refactor

**Files:**
- Create: `dot_local/lib/dot-files/resolve-project.sh`
- Modify: `dot_local/bin/executable_proj`
- Create: `scripts/test-resolve-and-fork.sh`

**Interfaces:**
- Produces (in `dot_local/lib/dot-files/resolve-project.sh`):
  - `resolve_dir_or_zoxide [arg]` — prints physical path (`pwd -P`) for empty arg (cwd), existing dir, or `zoxide query -- "$arg"`; returns non-zero without printing on miss.
  - `herdr_tui_find_by_label <label>` — prints workspace ID for exact label if `herdr` and `jq` are available and server is running (never starts server); prints nothing otherwise.
  - `herdr_gui_find_by_label <label>` — prints space ID for exact name if `herdr-app` and `jq` are available and app is running (never starts app); prints nothing otherwise.
  - `herdr_tui_dir_for_label <label>` — prints physical directory for a TUI workspace label (via first pane's `.cwd` / `.foreground_cwd`), or returns non-zero.
  - `herdr_gui_dir_for_label <label>` — prints physical directory for a GUI space label (via `.folder`), or returns non-zero.
  - `resolve_project_dir <arg> [ui_pref]` — resolves `<arg>` in `fork` order: (1) local dir (`[[ -d "$arg" ]]`), (2) herdr label checking `${ui_pref:-${PROJ_UI:-tui}}` first then falling back to the other backend (never starting herdr), (3) `zoxide query -- "$arg"`. Prints physical path or returns 1.
- Consumes: `jq`, `herdr`, `herdr-app`, `zoxide` (all optional; gracefully skipped when absent or not running).

- [ ] **Step 1: Write failing tests for the shared helper and `proj` precedence in `scripts/test-resolve-and-fork.sh`**

Create an executable bash test script using isolated temp directories and stubbed `herdr`, `herdr-app`, and `zoxide` binaries on `PATH` that asserts:
- `resolve_dir_or_zoxide` resolves an existing directory and falls back to `zoxide query`.
- `resolve_project_dir` prefers a local directory over a colliding herdr workspace label.
- `resolve_project_dir` resolves a TUI workspace label when `PROJ_UI=tui`, falls back to GUI when TUI misses, and prefers GUI when `PROJ_UI=gui`.
- `resolve_project_dir` falls back to `zoxide query` when neither dir nor herdr matches, and returns non-zero on unknown names.
- `proj -s <label>` still prefers the herdr workspace label over a local directory of the same name (verifying no regression).

- [ ] **Step 2: Run the test script to verify it fails**

Run: `bash scripts/test-resolve-and-fork.sh`
Expected: FAIL because `dot_local/lib/dot-files/resolve-project.sh` does not exist yet.

- [ ] **Step 3: Implement `dot_local/lib/dot-files/resolve-project.sh`**

Implement the 6 functions in **Interfaces** above. Keep all `jq`/`herdr`/`herdr-app`/`zoxide` lookups non-starting and silent on stderr. Canonicalize every returned path with `(cd "$found" && pwd -P)`.

- [ ] **Step 4: Refactor `dot_local/bin/executable_proj` to source the shared helper**

Source `"${XDG_DATA_HOME:-$HOME/.local/share}/../lib/dot-files/resolve-project.sh"` (or `"$HOME/.local/lib/dot-files/resolve-project.sh"`, with a fallback relative to `"${BASH_SOURCE[0]}"` so tests run directly against the source tree without requiring `chezmoi apply`). Delegate `resolve_dir`, `tui_find_by_label`, and `gui_find_by_label` to the helper. Quote `'do'` in `herdr-app 'do'` calls so `shellcheck` passes with zero warnings.

- [ ] **Step 5: Run tests and shellcheck**

Run: `bash scripts/test-resolve-and-fork.sh && shellcheck dot_local/lib/dot-files/resolve-project.sh dot_local/bin/executable_proj`
Expected: All tests PASS and `shellcheck` exits 0.

- [ ] **Step 6: Commit**

```bash
git add docs/superpowers/specs/2026-12-14-fork-and-agent-skills-design.md docs/superpowers/plans/2026-12-14-fork-and-agent-skills.md dot_local/lib/dot-files/resolve-project.sh dot_local/bin/executable_proj scripts/test-resolve-and-fork.sh
git commit -m "feat: extract shared project resolution helper for proj"
```

---

### Task 2: `fork <src> <dest>` Command

**Files:**
- Create: `dot_local/bin/executable_fork`
- Modify: `scripts/test-resolve-and-fork.sh`

**Interfaces:**
- Consumes: `resolve_project_dir` from `dot_local/lib/dot-files/resolve-project.sh` (resolved via `$HOME/.local/lib/dot-files/resolve-project.sh` with fallback relative to `BASH_SOURCE[0]`).
- Produces: CLI `fork [-h] <src> <dest>` exiting 0 on success, 2 on usage error, 1 on runtime error.

- [ ] **Step 1: Add failing tests for `fork` to `scripts/test-resolve-and-fork.sh`**

Add test cases covering:
- Clean git repo `<src>` with tracked files + untracked/gitignored junk (`node_modules/x`, `.env`): `<dest>` gets only tracked files, has a fresh `.git` with no commits and no remotes, and `zoxide add <dest>` is called.
- Dirty git repo `<src>` (modified tracked file + untracked file): warns on stderr, exits 0, `<dest>` contains committed `HEAD` version only and no untracked file.
- Non-git directory `<src>`: warns on stderr, exits 0, copies files into `<dest>`, initializes `.git`.
- Git repo `<src>` with 0 commits (unborn `HEAD`): warns on stderr, exits 0, copies files minus `.git` into `<dest>`, initializes fresh `.git`.
- `<dest>` already exists and is non-empty: fails with non-zero exit and leaves `<dest>` untouched.
- `<dest>` exists and is empty: succeeds.
- `<src>` collides between local dir and herdr label: forks the local dir.
- `<src>` resolved via herdr label and via zoxide query: both succeed.
- Missing args / `-h`: prints usage and exits 2 (missing args) or 0 (`-h`).

- [ ] **Step 2: Run the test script to verify new tests fail**

Run: `bash scripts/test-resolve-and-fork.sh`
Expected: FAIL because `dot_local/bin/executable_fork` does not exist yet.

- [ ] **Step 3: Implement `dot_local/bin/executable_fork`**

Implement `fork [-h] <src> <dest>`:
- Parse `-h` and validate exactly 2 positional args (`<src>` and `<dest>`).
- Resolve `<src>` via `resolve_project_dir "$src"`; die with clear message if not found.
- Check `<dest>`: if it exists and is not a directory, die; if it exists and has any entries (`find "$dest" -mindepth 1 -maxdepth 1 -print -quit`), die; otherwise `mkdir -p "$dest"` and resolve physical path `(cd "$dest" && pwd -P)`. Refuse if `<dest>` is inside `<src>` or equal to `<src>`.
- Git export path: if `git -C "$src" rev-parse --is-inside-work-tree >/dev/null 2>&1` and `git -C "$src" rev-parse --verify HEAD >/dev/null 2>&1`:
  - If `[[ -n "$(git -C "$src" status --porcelain)" ]]`, warn on stderr that uncommitted/untracked changes in `<src>` are not included.
  - Export via `git -C "$src" archive HEAD | tar -x -C "$dest"`.
- Fallback path (non-git or unborn `HEAD`):
  - Warn on stderr that `<src>` is not a git repo with commits and falling back to copying files (excluding `.git`).
  - Copy portably across GNU/BSD via `(cd "$src" && tar -cf - --exclude='.git' .) | tar -x -C "$dest"`.
- Run `git -C "$dest" init -q` (no auto-commit).
- If `command -v zoxide >/dev/null 2>&1`, run `zoxide add -- "$dest"`.
- Print a concise confirmation line showing `<src>` → `<dest>`.

- [ ] **Step 4: Run tests and shellcheck**

Run: `bash scripts/test-resolve-and-fork.sh && shellcheck dot_local/bin/executable_fork`
Expected: All tests PASS and `shellcheck` exits 0.

- [ ] **Step 5: Commit**

```bash
git add dot_local/bin/executable_fork scripts/test-resolve-and-fork.sh
git commit -m "feat: add fork command to bootstrap projects cleanly"
```

---

### Task 3: Verification Check Script, `.chezmoiignore`, and POSIX Cleanup

**Files:**
- Create: `scripts/check.sh`
- Modify: `.chezmoiignore`
- Modify: `dot_config/bash/bashrc.d/25-bling`
- Modify: `dot_config/bash/bashrc.d/95-ssh`
- Modify: `dot_config/bash/bashrc.d/97-zoxide`

**Interfaces:**
- Produces: executable `scripts/check.sh` exiting 0 when all checks pass and non-zero with clear diagnostics on any failure.

- [ ] **Step 1: Update `.chezmoiignore` to exclude repo-only non-dot paths**

Append `AGENTS.md`, `CLAUDE.md`, and `scripts` to `.chezmoiignore`. Do **not** add `.agents` or `.claude`.

- [ ] **Step 2: Clean up POSIX warnings in `bashrc.d`**

- `dot_config/bash/bashrc.d/25-bling`: replace `[[ "$*" == -* ]]` with a POSIX `case "$*" in -*) ... esac` check.
- `dot_config/bash/bashrc.d/95-ssh`: replace `&> /dev/null` with `>/dev/null 2>&1`.
- `dot_config/bash/bashrc.d/97-zoxide`: replace `[[ $- == *i* ]]` with `case $- in *i*) ... esac` and add `# shellcheck disable=SC3044` above the two bash-guarded `declare -F __zsh_like_cd` checks.

- [ ] **Step 3: Create `scripts/check.sh`**

Make `scripts/check.sh` verify:
1. POSIX syntax (`sh -n`) on every file in `dot_config/bash/bashrc.d/*`.
2. `shellcheck -s sh -S warning` on `dot_config/bash/bashrc.d/*` (when `shellcheck` is installed; print a clear notice if absent).
3. Bash syntax (`bash -n`) and `shellcheck -S warning` on `dot_local/bin/*`, `dot_local/lib/dot-files/*`, and `scripts/*.sh`.
4. Symlink target integrity: every `symlink_*` file in `dot_config/zsh/zshrc.d/` and `dot_claude/skills/` / `dot_gemini/skills/` (when present) has a relative target (never starting with `/` or `$HOME`) that resolves to an existing source-tree counterpart.
5. `.chezmoiignore` sanity: `AGENTS.md`, `CLAUDE.md`, and `scripts` are ignored; `.agents` and `.claude` are **not** listed in `.chezmoiignore`.
6. Run `bash scripts/test-resolve-and-fork.sh`.

- [ ] **Step 4: Run `scripts/check.sh` to verify everything passes**

Run: `bash scripts/check.sh`
Expected: Exit 0 with all checks passing.

- [ ] **Step 5: Commit**

```bash
git add .chezmoiignore scripts/check.sh dot_config/bash/bashrc.d/25-bling dot_config/bash/bashrc.d/95-ssh dot_config/bash/bashrc.d/97-zoxide
git commit -m "chore: add repo check script and clean up bashrc.d POSIX warnings"
```

---

### Task 4: In-Repo `AGENTS.md`, `CLAUDE.md` Symlink, Vendored `superpowers`, and `maintaining-chezmoi` Skill

**Files:**
- Create: `AGENTS.md`
- Create: `CLAUDE.md` (symlink → `AGENTS.md`)
- Create: `.agents/skills/<superpowers-skills>/...` (vendored from `/home/joel/.gemini/config/plugins/superpowers/skills/`)
- Create: `.agents/skills/maintaining-chezmoi/SKILL.md`
- Create: `.claude/skills` (symlink → `../.agents/skills`)

- [ ] **Step 1: Create `AGENTS.md` and `CLAUDE.md` symlink**

Write a concise, high-signal `AGENTS.md` covering:
- Repo purpose & architecture boundary: machine-level conventions here (Brew for system CLI tools, Mise for per-project runtimes—global mise config stays untracked; user overlays live in GNU Stow `--no-folding` repos, not here).
- Target platforms: macOS (BSD userland, zsh), Linux (Fedora, bash, `~` symlinked to `/var/home/joel`), and WSL. Never hardcode home paths or brew prefixes.
- Key layout & conventions: `dot_config/bash/bashrc.d/` (POSIX, shared with zsh via relative `symlink_*` in `zshrc.d`), `private_dot_ssh/private_config.d/` (`99-defaults.conf` last), `dot_local/bin/` + `dot_local/lib/dot-files/`, `dot_agents/skills/` + `dot_claude/skills/` + `dot_gemini/skills/` (deployed global skills), and repo-only files (`.agents/`, `.claude/`, `AGENTS.md`, `CLAUDE.md`, `scripts/`, `docs/`).
- Git rules: SSH remotes, 1Password-signed commits (never `--no-gpg-sign`), no AI co-author trailers.
- Verification workflow: run `scripts/check.sh` and `chezmoi diff` before finishing changes; use vendored skills in `.agents/skills/`.

Create relative symlink `CLAUDE.md` → `AGENTS.md`.

- [ ] **Step 2: Vendor `superpowers` skills into `.agents/skills/` and symlink `.claude/skills`**

Copy all skill directories from `/home/joel/.gemini/config/plugins/superpowers/skills/` into `.agents/skills/` (preserving subfiles such as `references/` and prompt templates so every skill is self-contained). Create relative symlink `.claude/skills` → `../.agents/skills`.

- [ ] **Step 3: Create `.agents/skills/maintaining-chezmoi/SKILL.md`**

Write a lightweight repo-maintenance skill with frontmatter (`name: maintaining-chezmoi`, `description: ...`) covering:
- Chezmoi source naming rules (`dot_`, `private_`, `executable_`, `symlink_`, `.tmpl`, and why literal `.agents/`/`.claude/` are omitted from `.chezmoiignore`).
- Adding/editing `bashrc.d` files and matching `zshrc.d` relative symlinks.
- Running `scripts/check.sh`, `chezmoi managed`, and `chezmoi diff` to verify changes safely without editing `~` directly.

- [ ] **Step 4: Verify `scripts/check.sh` and chezmoi ignore behavior**

Run: `bash scripts/check.sh && chezmoi managed | grep -E '^(AGENTS\.md|CLAUDE\.md|scripts/)' || echo "OK: repo-only files not managed"`
Expected: `scripts/check.sh` exits 0 and none of `AGENTS.md`, `CLAUDE.md`, `scripts/`, `.agents/`, `.claude/` appear in `chezmoi managed`.

- [ ] **Step 5: Commit**

```bash
git add AGENTS.md CLAUDE.md .agents .claude
git commit -m "chore: add AGENTS.md, vendored superpowers, and chezmoi maintenance skill"
```

---

### Task 5: Chezmoi-Installed Global Harness Skills

**Files:**
- Create: `dot_agents/skills/harness-shell/SKILL.md`
- Create: `dot_agents/skills/harness-ssh/SKILL.md`
- Create: `dot_agents/skills/harness-workspace/SKILL.md`
- Create: `dot_claude/skills/symlink_harness-shell`
- Create: `dot_claude/skills/symlink_harness-ssh`
- Create: `dot_claude/skills/symlink_harness-workspace`
- Create: `dot_gemini/skills/symlink_harness-shell`
- Create: `dot_gemini/skills/symlink_harness-ssh`
- Create: `dot_gemini/skills/symlink_harness-workspace`

- [ ] **Step 1: Author the three modular global skills in `dot_agents/skills/`**

Keep each skill compact, declarative, and focused on its domain (with valid `name` and `description` frontmatter):
- `dot_agents/skills/harness-shell/SKILL.md`: POSIX `bashrc.d` + zsh relative symlink pattern, numeric ordering (`00-env` through `97-zoxide`), Brew (system tools) vs. Mise (project runtimes) boundary, XDG base dirs (`CARGO_HOME`, `GOPATH`, `NPM_CONFIG_USERCONFIG`, `LESSHISTFILE`), GNU Stow `--no-folding` overlay convention, cross-platform macOS (BSD) / Linux (`~` → `/var/home/...`) / WSL gotchas, edit chezmoi source instead of harness-managed files in `~`.
- `dot_agents/skills/harness-ssh/SKILL.md`: `~/.ssh/config.d/` numeric ordering (`< 99-defaults.conf`), `~/.1password/agent.sock` across macOS/Linux/WSL, 1Password git commit signing (never `--no-gpg-sign`), `ProxyJump` over `ForwardAgent`, git SSH multiplexing disabled (`core.sshCommand`), `IdentitiesOnly yes` tip, `0600`/`0644` permissions for stowed SSH configs.
- `dot_agents/skills/harness-workspace/SKILL.md`: `proj` (default, `-s`, `-g`, `-t`, `-d`, `PROJ_UI`, `PROJ_AGENT`), `fork <src> <dest>` (resolution order, `git archive HEAD` + fresh `git init`, `zoxide add`), herdr TUI/GUI workspaces, `zoxide`, and Helix (`hx`) as `EDITOR`/`VISUAL`.

- [ ] **Step 2: Create individual relative symlink files in `dot_claude/skills/` and `dot_gemini/skills/`**

Each `symlink_harness-<topic>` file contains the single relative target:
`../../.agents/skills/harness-<topic>`

- [ ] **Step 3: Verify with `scripts/check.sh` and `chezmoi managed`**

Run: `bash scripts/check.sh && chezmoi managed | grep -E 'harness-(shell|ssh|workspace)'`
Expected: `scripts/check.sh` exits 0 (including symlink resolution checks), and `chezmoi managed` lists all 9 entries (3 canonical files under `.agents/skills/` + 3 symlinks under `.claude/skills/` + 3 symlinks under `.gemini/skills/`).

- [ ] **Step 4: Commit**

```bash
git add dot_agents dot_claude dot_gemini
git commit -m "feat: deploy global harness skills for shell, ssh, and workspace"
```

---

### Task 6: Update `README.md` and Run Full End-to-End Verification

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update `README.md` to document everything the repo provides**

Update `README.md` to clearly cover:
- Features list updated with `fork` and installed agent skills.
- `fork <src> <dest>` usage, resolution order (local dir → herdr workspace/space → zoxide), clean `git archive HEAD` + fresh `git init` behavior, warnings on dirty/non-git sources, and `zoxide add`.
- Installed global agent skills (`harness-shell`, `harness-ssh`, `harness-workspace`) deployed to `~/.agents/skills/` and symlinked into `~/.claude/skills/` and `~/.gemini/skills/`.
- Brief note on repo maintenance (`scripts/check.sh` for POSIX/shellcheck/symlink verification).

- [ ] **Step 2: Run full verification suite**

Run:
1. `bash scripts/check.sh`
2. `chezmoi managed | grep -E '(local/bin/(proj|fork)|local/lib/dot-files/resolve-project\.sh|harness-(shell|ssh|workspace))'`
3. Verify repo-only files are excluded: `! chezmoi managed | grep -E '(^AGENTS\.md$|^CLAUDE\.md$|^scripts/|^\.agents/skills/brainstorming|^\.claude/skills$)'`
4. `git status --short`

Expected: All commands pass with zero errors and clean expected output.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: document fork, installed agent skills, and check script in README"
```
