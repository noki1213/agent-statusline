#!/bin/bash
# Test runner for the status line scripts.
#   tests/run.sh            run all tests
#   UPDATE=1 tests/run.sh   rewrite the expected outputs in tests/expected/
#
# Each script runs from a copy in a temporary sandbox with its own HOME, git
# repositories, caches and a pinned clock, so the output is the same on every
# machine and the real settings and caches are never touched.

set -u

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$TESTS_DIR")"
EXPECTED_DIR="$TESTS_DIR/expected"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT

pass=0
fail=0

ok() { pass=$((pass + 1)); }
ng() {
	fail=$((fail + 1))
	printf 'FAIL: %s\n' "$1"
	[ -n "${2:-}" ] && printf '%s\n' "$2"
}

# assert_eq <name> <expected> <actual>
assert_eq() {
	if [ "$2" = "$3" ]; then
		ok
	else
		ng "$1" "  expected: $(printf '%q' "$2")"$'\n'"  actual:   $(printf '%q' "$3")"
	fi
}

# ---------- Sandbox ----------
export HOME="$SANDBOX/home"
export PATH="$TESTS_DIR/bin:$PATH"
export FAKE_NOW=1790000000 # Mon 2026-09-21 23:13:20 JST
export TZ="Asia/Tokyo"
export LANG="C"
unset LC_ALL LC_TIME
export TMPDIR="$SANDBOX/tmp"
export CCUSAGE_CACHE_FILE="$SANDBOX/tmp/ccusage.json"
export CCUSAGE_CACHE_TTL=999999999
export CCUSAGE_OVERAGE_STATE_FILE="$SANDBOX/tmp/overage.json"
export GH_VISIBILITY_SCRIPT="$TESTS_DIR/bin/vis"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

mkdir -p "$HOME/.config/gh" "$HOME/dev" "$TMPDIR" "$SANDBOX/app" "$SANDBOX/remotes"
printf 'github.com:\n    git_protocol: https\n    user: testuser\n' >"$HOME/.config/gh/hosts.yml"
printf '[init]\n\tdefaultBranch = main\n' >"$HOME/.gitconfig"
# Copies, so a local .env next to the real scripts is not loaded
cp "$ROOT_DIR"/*.sh "$SANDBOX/app/"
APP="$SANDBOX/app"

q() { git -C "$1" "${@:2}" >/dev/null 2>&1; }

# new_repo <name> <remote owner or "">
new_repo() {
	local dir="$HOME/dev/$1" remote
	git init -q "$dir"
	echo a >"$dir/a.txt"
	q "$dir" add a.txt
	q "$dir" commit -m init
	if [ -n "$2" ]; then
		remote="$SANDBOX/remotes/github.com/$2/$1.git"
		git init -q --bare "$remote"
		q "$dir" remote add origin "$remote"
		q "$dir" push -u origin main
	fi
}

new_repo clean testuser
new_repo unstaged testuser
echo new >"$HOME/dev/unstaged/new.txt"
new_repo staged testuser
echo b >"$HOME/dev/staged/b.txt"
q "$HOME/dev/staged" add b.txt
new_repo noremote ""
new_repo foreign someone
# The user name is only part of the owner's name
new_repo lookalike testuser-fork
new_repo diverged testuser
# Two local commits ahead and one remote commit behind
git clone -q "$SANDBOX/remotes/github.com/testuser/diverged.git" "$SANDBOX/other" 2>/dev/null
echo r >"$SANDBOX/other/r.txt"
q "$SANDBOX/other" add r.txt
q "$SANDBOX/other" commit -m remote
q "$SANDBOX/other" push origin main
q "$HOME/dev/diverged" fetch origin
for n in 1 2; do
	echo "$n" >"$HOME/dev/diverged/l$n.txt"
	q "$HOME/dev/diverged" add "l$n.txt"
	q "$HOME/dev/diverged" commit -m "local $n"
done
q "$HOME/dev/clean" worktree add -b feature "$HOME/dev/clean-feature"
# No commits yet, on a branch other than the default
git init -q -b trunk "$HOME/dev/empty"
# Detached HEAD
git clone -q "$HOME/dev/clean" "$HOME/dev/detached" 2>/dev/null
q "$HOME/dev/detached" checkout --detach
mkdir -p "$HOME/dev/plain" "${HOME}2/elsewhere"

# ---------- Golden output tests ----------
# golden <name> <actual output>; the sandbox path is written as <sandbox>
golden() {
	local file="$EXPECTED_DIR/$1.out"
	set -- "$1" "${2//$SANDBOX/<sandbox>}"
	if [ "${UPDATE:-}" = "1" ]; then
		printf '%s\n' "$2" >"$file"
		ok
	elif [ ! -f "$file" ]; then
		ng "$1" "  missing $file (run with UPDATE=1)"
	else
		local expected
		expected="$(cat "$file")"
		if [ "$expected" = "$2" ]; then
			ok
		else
			ng "$1" "$(diff <(printf '%s\n' "$expected" | cat -v) <(printf '%s\n' "$2" | cat -v))"
		fi
	fi
}

# claude_input <cwd> [five_hour_pct] [seven_day_pct] [effort]
claude_input() {
	jq -n --arg cwd "$1" --arg five "${2:-}" --arg seven "${3:-}" --arg effort "${4-high}" \
		--argjson r5 $((FAKE_NOW + 11700)) --argjson r7 $((FAKE_NOW + 461640)) '
		{model: {display_name: "Opus 4.5"}, cwd: $cwd, version: "2.1.80",
		 context_window: {used_percentage: 12.4, context_window_size: 200000}}
		+ (if $effort == "" then {} else {effort: {level: $effort}} end)
		+ (if $five == "" then {} else {rate_limits: {
			five_hour: {used_percentage: ($five | tonumber), resets_at: $r5},
			seven_day: {used_percentage: ($seven | tonumber), resets_at: $r7}}} end)'
}

claude() { claude_input "$@" | bash "$APP/statusline-claude.sh" 2>&1; }

for repo in clean unstaged staged noremote foreign lookalike diverged clean-feature empty detached plain; do
	golden "claude-$repo" "$(claude "$HOME/dev/$repo" 24.2 37)"
done
golden "claude-inside-git-dir" "$(claude "$HOME/dev/clean/.git" 24.2 37)"
golden "claude-no-limits" "$(claude "$HOME/dev/clean")"
golden "claude-no-effort" "$(claude "$HOME/dev/clean" 24.2 37 "")"
golden "claude-high-usage" "$(claude "$HOME/dev/clean" 63 88)"
golden "claude-no-reset-time" "$(claude_input "$HOME/dev/plain" 54.6 99.5 | jq 'del(.rate_limits[].resets_at)' | bash "$APP/statusline-claude.sh" 2>&1)"
golden "claude-home-sibling" "$(claude "${HOME}2/elsewhere" 24.2 37)"
golden "claude-no-vis-script" "$(GH_VISIBILITY_SCRIPT="$SANDBOX/missing" claude "$HOME/dev/clean" 24.2 37)"
golden "claude-empty-input" "$(printf '' | bash "$APP/statusline-claude.sh" 2>&1)"

# Over the plan limit: the cost at the first 100% reading becomes the baseline
printf '{"blocks":[{"costUSD":12.5}]}' >"$CCUSAGE_CACHE_FILE"
golden "claude-overage-first" "$(claude "$HOME/dev/clean" 100 40)"
printf '{"blocks":[{"costUSD":15.75}]}' >"$CCUSAGE_CACHE_FILE"
golden "claude-overage-later" "$(claude "$HOME/dev/clean" 100 40)"
rm -f "$CCUSAGE_CACHE_FILE" "$CCUSAGE_OVERAGE_STATE_FILE"

# agy_input <model>
agy_input() {
	jq -n --arg model "$1" '
		{model: {display_name: $model}, context_window: {used_percentage: 7},
		 task_count: 2, subagents: [{}, {}, {}],
		 quota: {
			"gemini-5h": {remaining_fraction: 0.91, reset_time: "2026-09-21T17:00:00Z"},
			"gemini-weekly": {remaining_fraction: 0.63, reset_time: "2026-09-24T12:00:00Z"},
			"3p-5h": {remaining_fraction: 1, reset_time: "2026-09-21T18:00:00Z"},
			"3p-weekly": {remaining_fraction: 0.42, reset_time: "2026-09-25T00:00:00Z"}}}'
}

agy() { (cd "$2" && agy_input "$1" | bash "$APP/statusline-agy.sh" 2>&1); }

golden "agy-gemini" "$(agy "Gemini 3 Pro" "$HOME/dev/clean")"
golden "agy-claude" "$(agy "Claude Sonnet 4.6" "$HOME/dev/diverged")"
golden "agy-inside-git-dir" "$(agy "Gemini 3 Pro" "$HOME/dev/clean/.git")"
golden "agy-no-quota" "$(cd "$HOME/dev/plain" && printf '{"model":{"display_name":"Gemini 3 Pro"}}' | bash "$APP/statusline-agy.sh" 2>&1)"

# copilot <cwd>
copilot() {
	jq -n --arg cwd "$1" '{cwd: $cwd, model: {display_name: "GPT-5"}, context_window: {used_percentage: 3}}' \
		| bash "$APP/statusline-copilot.sh" 2>&1
}

mkdir -p "$HOME/.cache/copilot-statusline"
cat >"$HOME/.cache/copilot-statusline/usage.json" <<'EOF'
{"copilot_plan": "individual", "quota_reset_date_utc": "2026-10-01T00:00:00.000Z",
 "quota_snapshots": {"premium_interactions": {"percent_remaining": 45.4, "entitlement": 300}}}
EOF
golden "copilot-staged" "$(copilot "$HOME/dev/staged")"
golden "copilot-foreign" "$(copilot "$HOME/dev/foreign")"
golden "copilot-inside-git-dir" "$(copilot "$HOME/dev/clean/.git")"
golden "copilot-empty" "$(copilot "$HOME/dev/empty")"
golden "copilot-no-vis-script" "$(GH_VISIBILITY_SCRIPT="$SANDBOX/missing" copilot "$HOME/dev/clean")"
rm -f "$HOME/.cache/copilot-statusline/usage.json"
golden "copilot-no-usage" "$(copilot "$HOME/dev/plain")"

# Subagent rows
transcript="$SANDBOX/session.jsonl"
mkdir -p "$SANDBOX/session/subagents"
printf '{"type":"assistant","effort":"medium"}\n' >"$transcript"
printf '{"agentType":"Explore"}' >"$SANDBOX/session/subagents/agent-a1.meta.json"
printf '{"effort":"low"}\n' >"$SANDBOX/session/subagents/agent-a2.jsonl"
subagent_input() {
	jq -n --arg t "$transcript" --argjson start $(((FAKE_NOW - 75) * 1000)) '
		{transcript_path: $t, columns: 60, tasks: [
			{id: "a1", status: "running", description: "Look through the code base for every caller", model: "claude-sonnet-4-5-20250929", effort: "high", startTime: $start},
			{id: "a2", status: "completed", type: "general-purpose", label: "Write tests", model: "claude-opus-4-5[1m]"},
			{id: "a3", status: "failed", name: "reviewer", description: "日本語の説明がとても長い場合は幅に合わせて切り詰める"}]}'
}
golden "subagent-rows" "$(subagent_input | bash "$APP/statusline-claude-subagent.sh" 2>&1)"

# ---------- Setup scripts ----------
# setup <script> <settings file relative to HOME> [initial content]: prints the resulting settings
setup() {
	local home="$SANDBOX/setup-home"
	rm -rf "$home"
	mkdir -p "$home/$(dirname "$2")"
	[ "$#" -ge 3 ] && printf '%s' "$3" >"$home/$2"
	HOME="$home" bash "$APP/$1" >/dev/null 2>&1 || echo "failed"
	jq -c . "$home/$2" 2>/dev/null || cat "$home/$2"
}

assert_eq "claude setup new file" \
	"{\"statusLine\":{\"type\":\"command\",\"command\":\"bash $APP/statusline-claude.sh\"},\"subagentStatusLine\":{\"type\":\"command\",\"command\":\"bash $APP/statusline-claude-subagent.sh\"}}" \
	"$(setup apply-claude-settings.sh .claude/settings.json)"
assert_eq "claude setup keeps other keys" \
	"{\"model\":\"opus\",\"statusLine\":{\"type\":\"command\",\"command\":\"bash $APP/statusline-claude.sh\"},\"subagentStatusLine\":{\"type\":\"command\",\"command\":\"bash $APP/statusline-claude-subagent.sh\"}}" \
	"$(setup apply-claude-settings.sh .claude/settings.json '{"model":"opus"}')"
assert_eq "claude setup empty file" \
	"$(setup apply-claude-settings.sh .claude/settings.json)" \
	"$(setup apply-claude-settings.sh .claude/settings.json '')"
assert_eq "claude setup broken file is left alone" \
	"failed"$'\n'"{" \
	"$(setup apply-claude-settings.sh .claude/settings.json '{')"
assert_eq "agy setup new file" \
	"{\"statusLine\":{\"type\":\"\",\"command\":\"bash $APP/statusline-agy.sh\",\"enabled\":true}}" \
	"$(setup apply-agy-settings.sh .gemini/antigravity-cli/settings.json)"
assert_eq "agy setup empty file" \
	"$(setup apply-agy-settings.sh .gemini/antigravity-cli/settings.json)" \
	"$(setup apply-agy-settings.sh .gemini/antigravity-cli/settings.json '')"

# A copy in a folder with a space and a quote: the written command still runs
SPACED_APP="$SANDBOX/my app's"
cp -R "$APP" "$SPACED_APP"
spaced_cmd=$(APP="$SPACED_APP" setup apply-claude-settings.sh .claude/settings.json | jq -r .statusLine.command)
assert_eq "claude setup quotes the path" "bash '$SANDBOX/my app'\\''s/statusline-claude.sh'" "$spaced_cmd"
assert_eq "claude setup command runs" "$(claude "$HOME/dev/clean")" \
	"$(claude_input "$HOME/dev/clean" | sh -c "$spaced_cmd" 2>&1)"
spaced_cmd=$(APP="$SPACED_APP" setup apply-agy-settings.sh .gemini/antigravity-cli/settings.json | jq -r .statusLine.command)
assert_eq "agy setup quotes the path" "bash '$SANDBOX/my app'\\''s/statusline-agy.sh'" "$spaced_cmd"

# ---------- Unit tests for lib.sh ----------
# shellcheck source=../lib.sh
source "$APP/lib.sh"

assert_eq "color_for_pct empty" "$GRAY" "$(color_for_pct "")"
assert_eq "color_for_pct 49" "$GREEN" "$(color_for_pct 49.4)"
assert_eq "color_for_pct 50" "$YELLOW" "$(color_for_pct 49.6)"
assert_eq "color_for_pct 80" "$RED" "$(color_for_pct 80)"

assert_eq "progress_bar 0" "░░░░░░░░░░" "$(progress_bar 0)"
assert_eq "progress_bar 34" "███░░░░░░░" "$(progress_bar 34)"
assert_eq "progress_bar 150" "██████████" "$(progress_bar 150)"
assert_eq "progress_bar marker on empty cell" "██░┃░░░░░░" "$(progress_bar 24 4)"
assert_eq "progress_bar marker on used cell" \
	"█${GREEN/38;/48;}${BLACK}┃${RESET}${GREEN}░░░░░░░░" "$(progress_bar 24 2 | sed 's/█$//')"

assert_eq "ideal_bar_pos no reset" "" "$(ideal_bar_pos 0 18000)"
assert_eq "ideal_bar_pos not started" "" "$(ideal_bar_pos $((FAKE_NOW + 18000)) 18000)"
assert_eq "ideal_bar_pos 13% -> cell 2" "2" "$(ideal_bar_pos $((FAKE_NOW + 15660)) 18000)"
assert_eq "ideal_bar_pos exact 20% -> cell 2" "2" "$(ideal_bar_pos $((FAKE_NOW + 14400)) 18000)"
assert_eq "ideal_bar_pos past reset" "10" "$(ideal_bar_pos $((FAKE_NOW - 60)) 18000)"

assert_eq "countdown past" "" "$(countdown $((FAKE_NOW - 1)))"
assert_eq "countdown hours" "   03h 15m" "$(countdown $((FAKE_NOW + 11700)))"
assert_eq "countdown days" "5d 08h 14m" "$(countdown $((FAKE_NOW + 461640)))"

assert_eq "reset_datetime" "(09/22 Tue 02:28)" "$(reset_datetime $((FAKE_NOW + 11700)))"
assert_eq "reset_datetime none" "" "$(reset_datetime 0)"

assert_eq "usage_line without reset" "${YELLOW}5h █████░░░░░  54%${RESET}" "$(usage_line 5h 54.4 0 18000)"
assert_eq "usage_line rounds the shown number only" "${YELLOW}1m  █████░░░░░  55%${RESET}" "$(usage_line "1m " 54.6 0 2592000)"
assert_eq "usage_line with reset" "${GREEN}5h ██░┃░░░░░░  24%${RESET} →    03h 15m (09/22 Tue 02:28)" \
	"$(usage_line 5h 24 $((FAKE_NOW + 11700)) 18000)"
assert_eq "usage_line_unknown" "${GRAY}7d ░░░░░░░░░░  --%${RESET}" "$(usage_line_unknown 7d)"
visible() { printf '%s' "$1" | sed $'s/\e\\[[0-9;]*m//g'; }
assert_eq "usage_line_unknown lines up with usage_line" \
	"$(visible "$(usage_line 7d 37 0 604800)" | wc -m)" "$(visible "$(usage_line_unknown 7d)" | wc -m)"

assert_eq "shorten_home home" "~" "$(shorten_home "$HOME")"
assert_eq "shorten_home below" "~/dev/a b" "$(shorten_home "$HOME/dev/a b")"
assert_eq "shorten_home sibling" "${HOME}2/x" "$(shorten_home "${HOME}2/x")"
assert_eq "shorten_home outside" "/tmp" "$(shorten_home /tmp)"

own() { is_own_remote "$1" testuser && echo yes || echo no; }
assert_eq "is_own_remote https" yes "$(own https://github.com/testuser/repo.git)"
assert_eq "is_own_remote ssh" yes "$(own git@github.com:testuser/repo.git)"
assert_eq "is_own_remote longer owner" no "$(own https://github.com/testuser-fork/repo.git)"
assert_eq "is_own_remote name in repo" no "$(own https://github.com/someone/testuser.git)"
assert_eq "is_own_remote other host" no "$(own https://gitlab.com/testuser/repo.git)"

assert_eq "git_repo_name main" "clean" "$(git_repo_name "$HOME/dev/clean")"
assert_eq "git_repo_name worktree" "clean" "$(git_repo_name "$HOME/dev/clean-feature")"

# ---------- Result ----------
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
