#!/bin/bash
set -euo pipefail

SETTINGS_DIR="$HOME/.claude"
SETTINGS_FILE="$SETTINGS_DIR/settings.json"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/statusline-claude.sh"
SUBAGENT_SCRIPT_PATH="$SCRIPT_DIR/statusline-claude-subagent.sh"

# The command runs in a shell, so a path with spaces or quotes is shell-quoted
SETTINGS_PATCH='
	def command($p): "bash " + (if $p | test("^[A-Za-z0-9_./-]+$") then $p else $p | @sh end);
	{statusLine: {type: "command", command: command($script)},
	 subagentStatusLine: {type: "command", command: command($subagent)}}'

# Create the directory if it doesn't exist
mkdir -p "$SETTINGS_DIR"

if [ -s "$SETTINGS_FILE" ]; then
    # Append statusLine and subagentStatusLine to the existing file.
    # Write back through the existing file so a symlinked settings.json stays a symlink
    tmp=$(mktemp)
    jq --arg script "$SCRIPT_PATH" --arg subagent "$SUBAGENT_SCRIPT_PATH" ". + ($SETTINGS_PATCH)" "$SETTINGS_FILE" > "$tmp"
    cat "$tmp" > "$SETTINGS_FILE"
    rm "$tmp"
    echo "✅ Added the statusLine and subagentStatusLine settings to your existing settings.json"
else
    # Create new
    jq -n --arg script "$SCRIPT_PATH" --arg subagent "$SUBAGENT_SCRIPT_PATH" "$SETTINGS_PATCH" > "$SETTINGS_FILE"
    echo "✅ Created settings.json with the statusLine and subagentStatusLine settings"
fi

echo "✨ Restart Claude Code to see the status line"
