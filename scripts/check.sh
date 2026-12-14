#!/usr/bin/env bash
# Repository verification script:
#   - POSIX syntax & shellcheck on bashrc.d/*
#   - Bash syntax & shellcheck on dot_local/bin/*, dot_local/lib/dot-files/*, scripts/*.sh
#   - Relative symlink integrity for zshrc.d and installed global skills
#   - .chezmoiignore sanity
#   - Unit tests for project resolution and fork

set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$REPO_ROOT"

FAILED=0

fail() {
	echo "ERROR: $*" >&2
	FAILED=1
}

echo "==> Checking bashrc.d POSIX syntax (sh -n)"
for f in dot_config/bash/bashrc.d/*; do
	[[ -f "$f" ]] || continue
	sh -n "$f" || fail "sh -n failed on $f"
done

echo "==> Checking bash scripts syntax (bash -n)"
for f in dot_local/bin/* dot_local/lib/dot-files/* scripts/*.sh; do
	[[ -f "$f" ]] || continue
	bash -n "$f" || fail "bash -n failed on $f"
done

if command -v shellcheck >/dev/null 2>&1; then
	echo "==> Running shellcheck (POSIX sh) on bashrc.d"
	shellcheck -s sh -S warning dot_config/bash/bashrc.d/* || fail "shellcheck (sh) failed on bashrc.d"

	echo "==> Running shellcheck (bash) on bin, lib, and scripts"
	shellcheck -S warning dot_local/bin/* dot_local/lib/dot-files/* scripts/*.sh || fail "shellcheck (bash) failed"
elif [[ -n "${SKIP_SHELLCHECK-}" ]]; then
	echo "NOTE: shellcheck not installed; skipping shellcheck checks (SKIP_SHELLCHECK is set)"
else
	fail "shellcheck not installed. It's in the harness Brewfile: run 'chezmoi apply' (or 'brew install shellcheck'), or set SKIP_SHELLCHECK=1"
fi

echo "==> Checking chezmoi symlink_* files (relative targets + valid source counterparts)"
check_symlink_dir() {
	local dir="$1" src_prefix="$2"
	[[ -d "$dir" ]] || return 0
	local f target
	for f in "$dir"/symlink_*; do
		[[ -f "$f" ]] || continue
		target=$(tr -d '\r\n' <"$f")
		if [[ -z "$target" || "$target" == /* || "$target" == *'$HOME'* ]]; then
			fail "$f has non-relative or invalid target: '$target'"
			continue
		fi
		# Map deployed target path (e.g. ../../bash/bashrc.d/00-env or ../../.agents/skills/foo)
		# back to its source counterpart.
		local resolved
		if [[ "$src_prefix" == "zshrc.d" ]]; then
			resolved="dot_config/bash/bashrc.d/$(basename "$target")"
		else
			resolved="dot_agents/skills/$(basename "$target")/SKILL.md"
		fi
		if [[ ! -e "$resolved" ]]; then
			fail "$f points to '$target' but expected source '$resolved' does not exist"
		fi
	done
}

check_symlink_dir "dot_config/zsh/zshrc.d" "zshrc.d"
check_symlink_dir "dot_claude/skills" "skills"
check_symlink_dir "dot_gemini/skills" "skills"

echo "==> Checking .chezmoiignore sanity"
for req in AGENTS.md CLAUDE.md scripts; do
	grep -qxF "$req" .chezmoiignore || fail ".chezmoiignore is missing required entry '$req'"
done
for forbidden in .agents .claude; do
	if grep -qxF "$forbidden" .chezmoiignore; then
		fail ".chezmoiignore must not list '$forbidden' (blocks dot_${forbidden#.} deployment)"
	fi
done

echo "==> Running unit tests"
bash scripts/test-resolve-and-fork.sh || fail "unit tests failed"

if ((FAILED != 0)); then
	echo "Checks FAILED." >&2
	exit 1
fi

echo "All checks passed."
