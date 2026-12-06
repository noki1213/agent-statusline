#!/bin/bash
set -euo pipefail

SETTINGS_DIR="$HOME/.gemini/antigravity-cli"
SETTINGS_FILE="$SETTINGS_DIR/settings.json"
SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/statusline-agy.sh"

# A path with spaces or quotes is shell-quoted
SETTINGS_PATCH='
	def command($p): "bash " + (if $p | test("^[A-Za-z0-9_./-]+$") then $p else $p | @sh end);
	{statusLine: {type: "", command: command($script), enabled: true}}'

# Create the directory if it doesn't exist
mkdir -p "$SETTINGS_DIR"

if [ -s "$SETTINGS_FILE" ]; then
    # Append statusLine to the existing file.
    # Write back through the existing file so a symlinked settings.json stays a symlink
    tmp=$(mktemp)
    jq --arg script "$SCRIPT_PATH" ". + ($SETTINGS_PATCH)" "$SETTINGS_FILE" > "$tmp"
    cat "$tmp" > "$SETTINGS_FILE"
    rm "$tmp"
    echo "✅ Added the statusLine setting to your existing settings.json"
else
    # Create new
    jq -n --arg script "$SCRIPT_PATH" "$SETTINGS_PATCH" > "$SETTINGS_FILE"
    echo "✅ Created settings.json with the statusLine setting"
fi

echo "✨ Restart Antigravity CLI to see the status line"
