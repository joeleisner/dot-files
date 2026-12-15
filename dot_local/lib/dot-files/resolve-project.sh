# shellcheck shell=bash
# Shared project-resolution helpers for proj and fork.
# Sourced by bash scripts in ~/.local/bin/.

# Print the physical path of an existing directory or zoxide query.
# Returns 1 without output if not found.
resolve_dir_or_zoxide() {
	local arg="${1-}" found
	if [[ -z "$arg" ]]; then
		pwd -P
	elif [[ -d "$arg" ]]; then
		(cd "$arg" && pwd -P)
	elif command -v zoxide >/dev/null 2>&1 && found=$(zoxide query -- "$arg" 2>/dev/null); then
		[[ -d "$found" ]] || return 1
		(cd "$found" && pwd -P)
	else
		return 1
	fi
}

# Print the workspace_id of a running TUI herdr workspace with exact label.
# Never starts a server.
herdr_tui_find_by_label() {
	command -v herdr >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
	herdr workspace list 2>/dev/null |
		jq -r --arg l "$1" '[.result.workspaces[]? | select(.label == $l)][0].workspace_id // empty' 2>/dev/null || true
}

# Print the id of a running Herdr GUI space with exact name.
# Never starts the app.
herdr_gui_find_by_label() {
	command -v herdr-app >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
	herdr-app ls 2>/dev/null |
		jq -r --arg l "$1" '[.spaces[]? | select(.name == $l)][0].id // empty' 2>/dev/null || true
}

# Print the physical directory for a TUI herdr workspace label, or return 1.
# Panes' working directories drift as you cd around, so take the shortest one
# across the workspace's panes: the project root, not a subdirectory.
# Never starts a server.
herdr_tui_dir_for_label() {
	local wid found
	wid=$(herdr_tui_find_by_label "$1")
	[[ -n "$wid" ]] || return 1
	found=$(herdr pane list 2>/dev/null |
		jq -r --arg w "$wid" '[.result.panes[]? | select(.workspace_id == $w) | .cwd, .foreground_cwd | strings | select(length > 0)] | sort_by(length) | .[0] // empty' 2>/dev/null || true)
	[[ -n "$found" && -d "$found" ]] || return 1
	(cd "$found" && pwd -P)
}

# Print the physical directory for a Herdr GUI space label, or return 1.
# Never starts the app.
herdr_gui_dir_for_label() {
	command -v herdr-app >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
	local found
	found=$(herdr-app ls 2>/dev/null |
		jq -r --arg l "$1" '[.spaces[]? | select(.name == $l) | .folder // empty | select(length > 0)][0] // empty' 2>/dev/null || true)
	[[ -n "$found" && -d "$found" ]] || return 1
	(cd "$found" && pwd -P)
}

# Resolve a project argument in fork order:
#   1. Existing local directory path
#   2. Herdr workspace/space label (checking preferred UI first, then fallback)
#   3. zoxide query
# Prints the physical directory path, or returns 1.
resolve_project_dir() {
	local arg="${1-}" ui="${2:-${PROJ_UI:-tui}}" first second found
	[[ -n "$arg" ]] || return 1

	if [[ -d "$arg" ]]; then
		(cd "$arg" && pwd -P)
		return 0
	fi

	if [[ "$ui" == gui ]]; then
		first=herdr_gui_dir_for_label
		second=herdr_tui_dir_for_label
	else
		first=herdr_tui_dir_for_label
		second=herdr_gui_dir_for_label
	fi

	if found=$("$first" "$arg") && [[ -n "$found" ]]; then
		echo "$found"
		return 0
	fi
	if found=$("$second" "$arg") && [[ -n "$found" ]]; then
		echo "$found"
		return 0
	fi

	resolve_dir_or_zoxide "$arg"
}
