#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
LIB_PATH="$REPO_ROOT/dot_local/lib/dot-files/resolve-project.sh"
PROJ_BIN="$REPO_ROOT/dot_local/bin/executable_proj"

TMPDIR_ROOT=$(mktemp -d)
trap 'rm -rf "$TMPDIR_ROOT"' EXIT

PASS=0
FAIL=0

assert_eq() {
	local name="$1" expected="$2" actual="$3"
	if [[ "$expected" == "$actual" ]]; then
		PASS=$((PASS + 1))
	else
		echo "FAIL: $name" >&2
		echo "  expected: $expected" >&2
		echo "  actual:   $actual" >&2
		FAIL=$((FAIL + 1))
	fi
}

assert_fail() {
	local name="$1"
	shift
	if "$@" >/dev/null 2>&1; then
		echo "FAIL: $name (expected non-zero exit)" >&2
		FAIL=$((FAIL + 1))
	else
		PASS=$((PASS + 1))
	fi
}

# Set up isolated fixture dirs and stub binaries
STUB_BIN="$TMPDIR_ROOT/bin"
mkdir -p "$STUB_BIN"
WORK_DIR="$TMPDIR_ROOT/work"
mkdir -p "$WORK_DIR/shared-name"
TUI_DIR="$TMPDIR_ROOT/tui-target"
GUI_DIR="$TMPDIR_ROOT/gui-target"
ZOX_DIR="$TMPDIR_ROOT/zox-target"
mkdir -p "$TUI_DIR/sub" "$GUI_DIR" "$ZOX_DIR"

TUI_DIR_P=$(cd "$TUI_DIR" && pwd -P)
GUI_DIR_P=$(cd "$GUI_DIR" && pwd -P)
ZOX_DIR_P=$(cd "$ZOX_DIR" && pwd -P)
LOCAL_SHARED_P=$(cd "$WORK_DIR/shared-name" && pwd -P)

FOCUS_LOG="$TMPDIR_ROOT/focus.log"

cat >"$STUB_BIN/herdr" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
	"workspace list")
		cat <<JSON
{"result":{"workspaces":[
  {"workspace_id":"ws-shared","label":"shared-name"},
  {"workspace_id":"ws-tui","label":"tui-only"},
  {"workspace_id":"ws-both","label":"both-ui"}
]}}
JSON
		;;
	"pane list")
		cat <<JSON
{"result":{"panes":[
  {"workspace_id":"ws-shared","cwd":"$TUI_DIR_P","foreground_cwd":"$TUI_DIR_P"},
  {"workspace_id":"ws-tui","cwd":"$TUI_DIR_P/sub","foreground_cwd":"$TUI_DIR_P/sub"},
  {"workspace_id":"ws-tui","cwd":"$TUI_DIR_P","foreground_cwd":"$TUI_DIR_P/sub"},
  {"workspace_id":"ws-both","cwd":"$TUI_DIR_P","foreground_cwd":"$TUI_DIR_P"}
]}}
JSON
		;;
	"workspace focus")
		echo "focus:\$3" >>"$FOCUS_LOG"
		;;
	"tab list")
		echo '{"result":{"tabs":[{"tab_id":"tab-1","label":"agent"}]}}'
		;;
	"tab focus")
		;;
	*)
		exit 1
		;;
esac
EOF
chmod +x "$STUB_BIN/herdr"

cat >"$STUB_BIN/herdr-app" <<EOF
#!/usr/bin/env bash
case "\$1" in
	ls)
		cat <<JSON
{"spaces":[
  {"id":"sp-gui","name":"gui-only","folder":"$GUI_DIR_P","tabs":[{"id":"t1","name":"agent"}]},
  {"id":"sp-both","name":"both-ui","folder":"$GUI_DIR_P","tabs":[{"id":"t2","name":"agent"}]}
]}
JSON
		;;
	*)
		exit 0
		;;
esac
EOF
chmod +x "$STUB_BIN/herdr-app"

ZOX_ADD_LOG="$TMPDIR_ROOT/zoxide-add.log"
cat >"$STUB_BIN/zoxide" <<EOF
#!/usr/bin/env bash
case "\$1" in
	query)
		shift
		[[ "\${1-}" == "--" ]] && shift
		if [[ "\${1-}" == "zox-proj" ]]; then
			echo "$ZOX_DIR_P"
			exit 0
		fi
		exit 1
		;;
	add)
		shift
		[[ "\${1-}" == "--" ]] && shift
		echo "\$1" >>"$ZOX_ADD_LOG"
		exit 0
		;;
esac
exit 1
EOF
chmod +x "$STUB_BIN/zoxide"

export PATH="$STUB_BIN:$PATH"

# --- Task 1 tests: shared resolution helper & proj precedence ---
if [[ ! -f "$LIB_PATH" ]]; then
	echo "FAIL: missing $LIB_PATH" >&2
	exit 1
fi

# shellcheck source=/dev/null
source "$LIB_PATH"

got=$(cd "$WORK_DIR" && resolve_dir_or_zoxide "shared-name")
assert_eq "resolve_dir_or_zoxide existing dir" "$LOCAL_SHARED_P" "$got"

got=$(cd "$WORK_DIR" && resolve_dir_or_zoxide "zox-proj")
assert_eq "resolve_dir_or_zoxide zoxide fallback" "$ZOX_DIR_P" "$got"

assert_fail "resolve_dir_or_zoxide unknown fails" resolve_dir_or_zoxide "does-not-exist"

got=$(cd "$WORK_DIR" && resolve_project_dir "shared-name")
assert_eq "resolve_project_dir prefers local dir over herdr label" "$LOCAL_SHARED_P" "$got"

got=$(cd "$WORK_DIR" && PROJ_UI=tui resolve_project_dir "tui-only")
assert_eq "resolve_project_dir resolves TUI label" "$TUI_DIR_P" "$got"

assert_eq "resolve_project_dir uses project root, not a pane's subdirectory" "$TUI_DIR_P" "$got"

got=$(cd "$WORK_DIR" && PROJ_UI=tui resolve_project_dir "gui-only")
assert_eq "resolve_project_dir falls back from TUI to GUI" "$GUI_DIR_P" "$got"

got=$(cd "$WORK_DIR" && PROJ_UI=tui resolve_project_dir "both-ui")
assert_eq "resolve_project_dir respects PROJ_UI=tui when both match" "$TUI_DIR_P" "$got"

got=$(cd "$WORK_DIR" && PROJ_UI=gui resolve_project_dir "both-ui")
assert_eq "resolve_project_dir respects PROJ_UI=gui when both match" "$GUI_DIR_P" "$got"

got=$(cd "$WORK_DIR" && resolve_project_dir "zox-proj")
assert_eq "resolve_project_dir falls back to zoxide" "$ZOX_DIR_P" "$got"

assert_fail "resolve_project_dir unknown fails" resolve_project_dir "nope-missing"

# proj -s still prefers workspace label over colliding local dir
rm -f "$FOCUS_LOG"
(cd "$WORK_DIR" && HERDR_ENV=1 bash "$PROJ_BIN" -s shared-name)
assert_eq "proj -s prefers herdr workspace label over local dir" "focus:ws-shared" "$(cat "$FOCUS_LOG")"

# --- Task 2 tests: fork <src> <dest> ---
FORK_BIN="$REPO_ROOT/dot_local/bin/executable_fork"

assert_exists() {
	local name="$1" path="$2"
	if [[ -e "$path" ]]; then
		PASS=$((PASS + 1))
	else
		echo "FAIL: $name (missing $path)" >&2
		FAIL=$((FAIL + 1))
	fi
}

assert_not_exists() {
	local name="$1" path="$2"
	if [[ ! -e "$path" ]]; then
		PASS=$((PASS + 1))
	else
		echo "FAIL: $name (unexpected $path)" >&2
		FAIL=$((FAIL + 1))
	fi
}

assert_contains() {
	local name="$1" needle="$2" haystack="$3"
	if [[ "$haystack" == *"$needle"* ]]; then
		PASS=$((PASS + 1))
	else
		echo "FAIL: $name (missing '$needle' in '$haystack')" >&2
		FAIL=$((FAIL + 1))
	fi
}

if [[ ! -f "$FORK_BIN" ]]; then
	echo "FAIL: missing $FORK_BIN" >&2
	exit 1
fi

# Usage & -h
set +e
bash "$FORK_BIN" -h >/dev/null 2>&1
rc_help=$?
bash "$FORK_BIN" >/dev/null 2>&1
rc_missing=$?
set -e
assert_eq "fork -h exits 0" "0" "$rc_help"
assert_eq "fork missing args exits 2" "2" "$rc_missing"

# Create a clean git repo template with tracked + ignored/untracked junk
GIT_SRC="$TMPDIR_ROOT/git-template"
mkdir -p "$GIT_SRC/node_modules"
(
	cd "$GIT_SRC"
	git init -q
	git config user.name "Test"
	git config user.email "test@example.com"
	git config commit.gpgsign false
	printf 'node_modules/\n.env\n' >.gitignore
	printf 'v1\n' >app.txt
	git add .gitignore app.txt
	git commit -q -m "initial"
	printf 'secret\n' >.env
	printf 'junk\n' >node_modules/pkg.js
)

rm -f "$ZOX_ADD_LOG"
CLEAN_DEST="$TMPDIR_ROOT/clean-dest"
stderr_out=$(bash "$FORK_BIN" "$GIT_SRC" "$CLEAN_DEST" 2>&1 >/dev/null)
assert_exists "clean fork copies tracked file" "$CLEAN_DEST/app.txt"
assert_not_exists "clean fork excludes .env" "$CLEAN_DEST/.env"
assert_not_exists "clean fork excludes node_modules" "$CLEAN_DEST/node_modules"
assert_exists "clean fork initializes .git" "$CLEAN_DEST/.git"
assert_fail "clean fork has no commits (no auto-commit)" git -C "$CLEAN_DEST" rev-parse --verify HEAD
assert_eq "clean fork has no remotes" "" "$(git -C "$CLEAN_DEST" remote)"
assert_eq "clean fork registers with zoxide add" "$(cd "$CLEAN_DEST" && pwd -P)" "$(tail -n1 "$ZOX_ADD_LOG")"
assert_eq "clean fork has no warnings on clean repo" "" "$stderr_out"

# Dirty git repo: warns on stderr, exports HEAD only
printf 'v2-uncommitted\n' >"$GIT_SRC/app.txt"
printf 'untracked\n' >"$GIT_SRC/extra.txt"
DIRTY_DEST="$TMPDIR_ROOT/dirty-dest"
stderr_out=$(bash "$FORK_BIN" "$GIT_SRC" "$DIRTY_DEST" 2>&1 >/dev/null)
assert_contains "dirty fork warns on stderr" "uncommitted" "$stderr_out"
assert_eq "dirty fork exports committed HEAD version" "v1" "$(cat "$DIRTY_DEST/app.txt")"
assert_not_exists "dirty fork excludes untracked file" "$DIRTY_DEST/extra.txt"

# Non-git directory: warns, falls back to copy, runs git init
NONGIT_SRC="$TMPDIR_ROOT/nongit-src"
mkdir -p "$NONGIT_SRC"
printf 'hello\n' >"$NONGIT_SRC/readme.txt"
NONGIT_DEST="$TMPDIR_ROOT/nongit-dest"
stderr_out=$(bash "$FORK_BIN" "$NONGIT_SRC" "$NONGIT_DEST" 2>&1 >/dev/null)
assert_contains "non-git fork warns on stderr" "git" "$stderr_out"
assert_eq "non-git fork copies files" "hello" "$(cat "$NONGIT_DEST/readme.txt")"
assert_exists "non-git fork runs git init" "$NONGIT_DEST/.git"

# Unborn HEAD git repo (0 commits): warns, copies minus .git, runs fresh git init
UNBORN_SRC="$TMPDIR_ROOT/unborn-src"
mkdir -p "$UNBORN_SRC"
git -C "$UNBORN_SRC" init -q
printf 'fresh\n' >"$UNBORN_SRC/file.txt"
UNBORN_DEST="$TMPDIR_ROOT/unborn-dest"
stderr_out=$(bash "$FORK_BIN" "$UNBORN_SRC" "$UNBORN_DEST" 2>&1 >/dev/null)
assert_contains "unborn git fork warns on stderr" "commit" "$stderr_out"
assert_eq "unborn git fork copies files" "fresh" "$(cat "$UNBORN_DEST/file.txt")"
assert_exists "unborn git fork initializes .git" "$UNBORN_DEST/.git"

# Existing non-empty dest fails without altering it
NONEMPTY_DEST="$TMPDIR_ROOT/nonempty-dest"
mkdir -p "$NONEMPTY_DEST"
printf 'keep\n' >"$NONEMPTY_DEST/keep.txt"
assert_fail "fork refuses non-empty dest" bash "$FORK_BIN" "$GIT_SRC" "$NONEMPTY_DEST"
assert_eq "non-empty dest untouched" "keep" "$(cat "$NONEMPTY_DEST/keep.txt")"
assert_not_exists "non-empty dest did not receive template files" "$NONEMPTY_DEST/app.txt"

# Existing empty dest succeeds
EMPTY_DEST="$TMPDIR_ROOT/empty-dest"
mkdir -p "$EMPTY_DEST"
bash "$FORK_BIN" "$GIT_SRC" "$EMPTY_DEST" >/dev/null 2>&1
assert_exists "empty dest succeeds" "$EMPTY_DEST/app.txt"

# Collision between local dir and herdr label: local dir wins
printf 'from-local\n' >"$WORK_DIR/shared-name/origin.txt"
printf 'from-tui\n' >"$TUI_DIR/origin.txt"
COLLIDE_DEST="$TMPDIR_ROOT/collide-dest"
(cd "$WORK_DIR" && bash "$FORK_BIN" shared-name "$COLLIDE_DEST" >/dev/null 2>&1)
assert_eq "fork prefers local dir over herdr label" "from-local" "$(cat "$COLLIDE_DEST/origin.txt")"

# Resolve <src> via herdr label and via zoxide query
HERDR_DEST="$TMPDIR_ROOT/herdr-dest"
(cd "$WORK_DIR" && bash "$FORK_BIN" tui-only "$HERDR_DEST" >/dev/null 2>&1)
assert_eq "fork resolves herdr label" "from-tui" "$(cat "$HERDR_DEST/origin.txt")"

printf 'from-zox\n' >"$ZOX_DIR/origin.txt"
ZOX_DEST="$TMPDIR_ROOT/zox-dest"
(cd "$WORK_DIR" && bash "$FORK_BIN" zox-proj "$ZOX_DEST" >/dev/null 2>&1)
assert_eq "fork resolves zoxide query" "from-zox" "$(cat "$ZOX_DEST/origin.txt")"

# --- Review fix tests ---
# 1. BASH_SOURCE-relative resolve-project.sh wins over a stale $HOME copy
POISON_HOME="$TMPDIR_ROOT/poison-home"
mkdir -p "$POISON_HOME/.local/lib/dot-files"
cat >"$POISON_HOME/.local/lib/dot-files/resolve-project.sh" <<'EOF'
resolve_project_dir() { echo "/nonexistent-poison"; return 1; }
resolve_dir_or_zoxide() { echo "/nonexistent-poison"; return 1; }
herdr_tui_find_by_label() { :; }
herdr_gui_find_by_label() { :; }
EOF
POISON_DEST="$TMPDIR_ROOT/poison-dest"
HOME="$POISON_HOME" bash "$FORK_BIN" "$GIT_SRC" "$POISON_DEST" >/dev/null 2>&1 || true
assert_exists "fork uses source-relative lib over stale HOME copy" "$POISON_DEST/app.txt"
rm -f "$FOCUS_LOG"
(cd "$WORK_DIR" && HOME="$POISON_HOME" HERDR_ENV=1 bash "$PROJ_BIN" -s shared-name >/dev/null 2>&1 || true)
assert_eq "proj uses source-relative lib over stale HOME copy" "focus:ws-shared" "$(cat "$FOCUS_LOG" 2>/dev/null || true)"

# 2. Self-nesting dest rejected without creating dirs inside <src>
assert_fail "fork rejects dest nested inside src" bash "$FORK_BIN" "$GIT_SRC" "$GIT_SRC/nested/sub"
assert_not_exists "rejected nested dest did not mutate src" "$GIT_SRC/nested"

# 3. Untracked/gitignored subdir inside a parent git repo falls back instead of exporting empty
mkdir -p "$GIT_SRC/node_modules/sub-template"
printf 'from-ignored-sub\n' >"$GIT_SRC/node_modules/sub-template/index.js"
IGNORED_SUB_DEST="$TMPDIR_ROOT/ignored-sub-dest"
stderr_out=$(bash "$FORK_BIN" "$GIT_SRC/node_modules/sub-template" "$IGNORED_SUB_DEST" 2>&1 >/dev/null)
assert_contains "ignored subdir inside parent git repo warns" "tracked" "$stderr_out"
assert_eq "ignored subdir falls back to copying files" "from-ignored-sub" "$(cat "$IGNORED_SUB_DEST/index.js" 2>/dev/null || true)"
assert_exists "ignored subdir dest gets fresh git init" "$IGNORED_SUB_DEST/.git"

# 4. Non-git fallback skips secrets and dependency dirs but keeps example env files
SECRETS_SRC="$TMPDIR_ROOT/secrets-src"
mkdir -p "$SECRETS_SRC/node_modules/pkg" "$SECRETS_SRC/.venv/bin" "$SECRETS_SRC/lib/__pycache__" "$SECRETS_SRC/lib/node_modules"
printf 'code\n' >"$SECRETS_SRC/lib/main.py"
printf 'SECRET=1\n' >"$SECRETS_SRC/.env"
printf 'SECRET=2\n' >"$SECRETS_SRC/.env.local"
printf 'SECRET=3\n' >"$SECRETS_SRC/lib/.env.production"
printf 'SECRET=\n' >"$SECRETS_SRC/.env.example"
printf 'dep\n' >"$SECRETS_SRC/node_modules/pkg/index.js"
printf 'dep\n' >"$SECRETS_SRC/lib/node_modules/x.js"
printf 'py\n' >"$SECRETS_SRC/.venv/bin/python"
printf 'pyc\n' >"$SECRETS_SRC/lib/__pycache__/main.pyc"
SECRETS_DEST="$TMPDIR_ROOT/secrets-dest"
bash "$FORK_BIN" "$SECRETS_SRC" "$SECRETS_DEST" >/dev/null 2>&1
assert_eq "fallback copies regular files" "code" "$(cat "$SECRETS_DEST/lib/main.py" 2>/dev/null || true)"
assert_exists "fallback keeps .env.example" "$SECRETS_DEST/.env.example"
assert_not_exists "fallback skips .env" "$SECRETS_DEST/.env"
assert_not_exists "fallback skips .env.local" "$SECRETS_DEST/.env.local"
assert_not_exists "fallback skips nested .env.production" "$SECRETS_DEST/lib/.env.production"
assert_not_exists "fallback skips node_modules" "$SECRETS_DEST/node_modules"
assert_not_exists "fallback skips nested node_modules" "$SECRETS_DEST/lib/node_modules"
assert_not_exists "fallback skips .venv" "$SECRETS_DEST/.venv"
assert_not_exists "fallback skips __pycache__" "$SECRETS_DEST/lib/__pycache__"

# 5. Forking a monorepo subdirectory only warns about changes inside that subdirectory
MONO_SRC="$TMPDIR_ROOT/mono"
mkdir -p "$MONO_SRC/pkg" "$MONO_SRC/other"
(
	cd "$MONO_SRC"
	git init -q
	git config user.name "Test"
	git config user.email "test@example.com"
	git config commit.gpgsign false
	printf 'a\n' >pkg/a.txt
	printf 'b\n' >other/b.txt
	git add .
	git commit -q -m "initial"
	printf 'dirty\n' >other/b.txt
)
MONO_DEST="$TMPDIR_ROOT/mono-dest"
stderr_out=$(bash "$FORK_BIN" "$MONO_SRC/pkg" "$MONO_DEST" 2>&1 >/dev/null)
assert_eq "subdir fork ignores changes elsewhere in the repo" "" "$stderr_out"
assert_exists "subdir fork exports the subdirectory" "$MONO_DEST/a.txt"
assert_not_exists "subdir fork leaves out the rest of the repo" "$MONO_DEST/other"
printf 'dirty\n' >"$MONO_SRC/pkg/a.txt"
MONO_DIRTY_DEST="$TMPDIR_ROOT/mono-dirty-dest"
stderr_out=$(bash "$FORK_BIN" "$MONO_SRC/pkg" "$MONO_DIRTY_DEST" 2>&1 >/dev/null)
assert_contains "subdir fork warns about changes inside it" "uncommitted" "$stderr_out"

# 6. A failed copy leaves no partial <dest> behind
FAIL_BIN="$TMPDIR_ROOT/fail-bin"
mkdir -p "$FAIL_BIN"
printf '#!/usr/bin/env bash\nexit 1\n' >"$FAIL_BIN/tar"
chmod +x "$FAIL_BIN/tar"
FAILED_DEST="$TMPDIR_ROOT/failed-dest/nested"
assert_fail "fork exits non-zero when the copy fails" env PATH="$FAIL_BIN:$PATH" bash "$FORK_BIN" "$GIT_SRC" "$FAILED_DEST"
assert_not_exists "failed fork removes the <dest> it created" "$FAILED_DEST"
FAILED_EMPTY_DEST="$TMPDIR_ROOT/failed-empty-dest"
mkdir -p "$FAILED_EMPTY_DEST"
assert_fail "fork into existing empty dir exits non-zero when the copy fails" env PATH="$FAIL_BIN:$PATH" bash "$FORK_BIN" "$NONGIT_SRC" "$FAILED_EMPTY_DEST"
assert_exists "failed fork keeps a <dest> that already existed" "$FAILED_EMPTY_DEST"
assert_eq "failed fork empties a <dest> that already existed" "" "$(find "$FAILED_EMPTY_DEST" -mindepth 1)"

echo "Results: $PASS passed, $FAIL failed"
((FAIL == 0))
