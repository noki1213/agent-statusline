#!/bin/bash
# Shared by the status line scripts: colors, usage bars and reset times.
# Sourced, not run.

# ---------- ANSI colors ----------
GREEN=$'\e[38;2;51;165;165m'
YELLOW=$'\e[38;2;244;201;128m'
RED=$'\e[38;2;252;156;156m'
BLUE=$'\e[38;2;74;143;191m'
CYAN=$'\e[38;2;74;174;200m'
WHITE=$'\e[38;2;196;196;196m'
GRAY=$'\e[38;2;74;88;92m'
BLACK=$'\e[38;2;0;0;0m'
RESET=$'\e[0m'
DIM=$'\e[2m'

# ---------- Return a color based on the usage percentage ----------
color_for_pct() {
	local pct="$1"
	if [ -z "$pct" ] || [ "$pct" = "null" ]; then
		printf '%s' "$GRAY"
		return
	fi
	local ipct
	ipct=$(printf "%.0f" "$pct" 2>/dev/null || echo "0")
	if [ "$ipct" -ge 80 ]; then
		printf '%s' "$RED"
	elif [ "$ipct" -ge 50 ]; then
		printf '%s' "$YELLOW"
	else
		printf '%s' "$GREEN"
	fi
}

# ---------- Progress bar (10 segments) ----------
# $1: actual usage percentage, $2: ideal-position cell number (1-10, optional)
progress_bar() {
	local pct="$1"
	local ideal="${2:-}"
	local filled
	filled=$(awk "BEGIN{printf \"%d\", int($pct / 10 + 0.5)}" 2>/dev/null || echo 0)
	[ "$filled" -gt 10 ] 2>/dev/null && filled=10
	[ "$filled" -lt 0 ] 2>/dev/null && filled=0
	# The caller draws the bar in color_for_pct's color; a marker on a filled cell
	# is drawn black (the terminal background) on that color, so the used cell stays visible
	local fg bg
	fg=$(color_for_pct "$pct")
	bg="${fg/38;/48;}"
	local bar=""
	for i in $(seq 1 10); do
		if [ -n "$ideal" ] && [ "$i" -eq "$ideal" ]; then
			if [ "$i" -le "$filled" ]; then
				bar="${bar}${bg}${BLACK}┃${RESET}${fg}"
			else
				bar="${bar}┃"
			fi
		elif [ "$i" -le "$filled" ]; then
			bar="${bar}█"
		else
			bar="${bar}░"
		fi
	done
	printf '%s' "$bar"
}

# ---------- Calculate the ideal-position cell (worked back from the reset time) ----------
# reset time - window width = start time; derive the elapsed fraction from the difference with the current time
ideal_bar_pos() {
	local reset_epoch="$1"
	local window_sec="$2"
	[ -z "$reset_epoch" ] || [ "$reset_epoch" = "0" ] && echo "" && return
	local now
	now=$(date +%s)
	local start=$(( reset_epoch - window_sec ))
	local elapsed=$(( now - start ))
	[ "$elapsed" -le 0 ] && echo "" && return
	# The marker goes in the cell that contains the elapsed fraction (e.g. 13% -> cell 2)
	local pos
	pos=$(awk "BEGIN{p=int($elapsed * 10 / $window_sec); if (p * $window_sec < $elapsed * 10) p++; printf \"%d\", p}" 2>/dev/null || echo "")
	[ "$pos" -gt 10 ] 2>/dev/null && pos=10
	[ "$pos" -lt 1 ] 2>/dev/null && pos=1
	echo "$pos"
}

# ---------- Convert epoch seconds to remaining time in Xd XXh XXm format ----------
countdown() {
	local epoch="$1"
	[ -z "$epoch" ] || [ "$epoch" = "0" ] && echo "" && return
	local now
	now=$(date +%s)
	local diff=$(( epoch - now ))
	[ "$diff" -le 0 ] && echo "" && return
	local days=$(( diff / 86400 ))
	local hours=$(( (diff % 86400) / 3600 ))
	local mins=$(( (diff % 3600) / 60 ))
	if [ "$days" -eq 0 ]; then
		printf '   %02dh %02dm' "$hours" "$mins"
	else
		printf '%dd %02dh %02dm' "$days" "$hours" "$mins"
	fi
}

# ---------- Build a reset-time string from epoch seconds ----------
# Format like "(03/18 Wed 14:32)"
reset_datetime() {
	local epoch="$1"
	[ -z "$epoch" ] || [ "$epoch" = "0" ] && echo "" && return
	local dt
	# Use Japanese weekday names (e.g. "土") only in a Japanese locale
	if [[ "${LANG:-}" == *"ja"* ]] || [[ "${LC_ALL:-}" == *"ja"* ]] || [[ "${LC_TIME:-}" == *"ja"* ]]; then
		dt=$(LC_TIME="ja_JP.UTF-8" date -r "$epoch" +'%m/%d %a %H:%M')
	else
		dt=$(date -r "$epoch" +'%m/%d %a %H:%M')
	fi
	printf '(%s)' "$dt"
}

# ---------- Usage row ----------
# Print "<label> <bar> NN% → <time left> (<reset time>)" in the usage color.
# The bar's pace marker and the reset part are left out when the reset time is unknown.
# $1: label, $2: used percentage, $3: reset epoch (0 if unknown), $4: window length in seconds
usage_line() {
	local label="$1" pct="$2" reset="$3" window="$4" line left
	line="$(color_for_pct "$pct")${label} $(progress_bar "$pct" "$(ideal_bar_pos "$reset" "$window")")"
	line+=" $(printf '%3s' "$(printf '%.0f' "$pct" 2>/dev/null)")%${RESET}"
	left=$(countdown "$reset")
	[ -n "$left" ] && line+=" → ${left} $(reset_datetime "$reset")"
	printf '%s' "$line"
}

# Gray placeholder row for a usage that is not known yet, the same width as usage_line
usage_line_unknown() {
	printf '%s' "${GRAY}${1} ░░░░░░░░░░  --%${RESET}"
}

# ---------- Path with the home directory shown as ~ ----------
# Only the home directory itself or a path below it is shortened, so a sibling
# such as "${HOME}2" is left as is
shorten_home() {
	case "$1" in
	"$HOME") printf '%s' '~' ;;
	"$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
	*) printf '%s' "$1" ;;
	esac
}

# ---------- Repo name ----------
# Print the repo name for a directory. In a linked worktree, use the main
# worktree's folder name rather than the worktree's own folder name.
git_repo_name() {
	local dir="$1" top gitdir common main
	{
		read -r top
		read -r gitdir
		read -r common
	} < <(git -C "$dir" --no-optional-locks rev-parse --show-toplevel --absolute-git-dir --path-format=absolute --git-common-dir 2>/dev/null)
	if [ -n "$gitdir" ] && [ "$gitdir" != "$common" ]; then
		main=$(git -C "$dir" --no-optional-locks worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')
		[ -n "$main" ] && top="$main"
	fi
	basename "$top"
}

# ---------- Own repository ----------
# Succeed when a remote URL points to a repository of the given GitHub user:
# github.com/<user>/ (HTTPS) or github.com:<user>/ (SSH)
is_own_remote() {
	case "$1" in
	*"github.com/$2/"* | *"github.com:$2/"*) return 0 ;;
	*) return 1 ;;
	esac
}

# ---------- Git state ----------
# Set the git_* variables for a directory. The git line's color:
#   red    unstaged changes (including untracked files)
#   yellow staged changes only
#   blue   no remote, or unpushed/unpulled commits (shown as ↑N ↓N)
#   green  clean and in sync with the upstream
#   none   someone else's repository (origin is not under github.com/<GitHub user>/)
git_info() {
	local dir="$1" has_remote github_user remote_url porcelain has_unstaged has_staged
	git_branch=""
	git_repo=""
	git_toplevel=""
	git_line_color="$GREEN"
	git_no_remote=false
	git_not_owned=false
	git_unpushed=0
	git_behind=0
	{ [ -n "$dir" ] && [ -d "$dir" ]; } || return 0

	# symbolic-ref also names the branch of a repo with no commits yet; a
	# detached HEAD falls through to rev-parse, which prints "HEAD"
	git_branch=$(git -C "$dir" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null ||
		git -C "$dir" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null || true)
	[ -n "$git_branch" ] || return 0
	git_toplevel=$(git -C "$dir" --no-optional-locks rev-parse --show-toplevel 2>/dev/null || true)
	git_repo=$(git_repo_name "$dir")

	has_remote=$(git -C "$dir" --no-optional-locks remote 2>/dev/null | wc -l | tr -d ' ')

	# Someone else's repository (one that was just cloned): no color, no ↑↓
	if [ "$has_remote" -gt 0 ]; then
		github_user=$(grep '^\s*user:' ~/.config/gh/hosts.yml 2>/dev/null | head -1 | awk '{print $2}')
		if [ -n "$github_user" ]; then
			remote_url=$(git -C "$dir" --no-optional-locks remote get-url origin 2>/dev/null || true)
			if [ -n "$remote_url" ] && ! is_own_remote "$remote_url" "$github_user"; then
				git_not_owned=true
				git_line_color=""
				return 0
			fi
		fi
	fi

	porcelain=$(git -C "$dir" --no-optional-locks status --porcelain 2>/dev/null || true)
	# Unstaged changes: the 2nd column is not a space
	has_unstaged=$(echo "$porcelain" | grep -c '^.[^ ]' 2>/dev/null || true)
	# Staged changes: the 1st column shows a change and the 2nd is a space
	has_staged=$(echo "$porcelain" | grep -c '^[^ ?] ' 2>/dev/null || true)

	if [ "$has_unstaged" -gt 0 ]; then
		git_line_color="$RED"
	elif [ "$has_staged" -gt 0 ]; then
		git_line_color="$YELLOW"
	elif [ "$has_remote" -eq 0 ]; then
		git_line_color="$BLUE"
		git_no_remote=true
	else
		git_unpushed=$(git -C "$dir" --no-optional-locks rev-list "@{u}..HEAD" --count 2>/dev/null || echo 0)
		git_behind=$(git -C "$dir" --no-optional-locks rev-list "HEAD..@{u}" --count 2>/dev/null || echo 0)
		if [ "$git_unpushed" -gt 0 ] || [ "$git_behind" -gt 0 ]; then
			git_line_color="$BLUE"
		fi
	fi
}

# ---------- Git line ----------
# Print "<icon> <repo> [<branch>] ↑N ↓N" in the git line color from the
# git_* variables set by git_info; nothing outside a repo. The icon comes
# from the command in $GH_VISIBILITY_SCRIPT, given the repo's top folder,
# and falls back to the Git icon.
GIT_ICON=$'\xef\x84\xa6' # U+F126 (Nerd Font code-fork)
git_line() {
	local script="${GH_VISIBILITY_SCRIPT:-gh-visibility.sh}" vis="" push_mark=""
	[ -n "$git_branch" ] || return 0
	if [ -z "$git_repo" ]; then
		printf '%s' "${git_line_color}${GIT_ICON} [${git_branch}]${RESET}"
		return 0
	fi
	if command -v "$script" >/dev/null 2>&1 || [ -x "$script" ]; then
		vis=$("$script" "$git_toplevel" 2>/dev/null || echo "")
	fi
	if ! $git_no_remote; then
		[ "$git_unpushed" -gt 0 ] && push_mark="${push_mark} ↑${git_unpushed}"
		[ "$git_behind" -gt 0 ] && push_mark="${push_mark} ↓${git_behind}"
	fi
	printf '%s' "${git_line_color}${vis:-$GIT_ICON} ${git_repo} [${git_branch}]${push_mark}${RESET}"
}
