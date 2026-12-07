#!/usr/bin/env bash
# Diff VaultKit's query results against the real Obsidian Tasks plugin, query by query.
#
# Usage: Tools/compare/compare.sh <vault-folder> <note.md>
#
# Needs Obsidian running with <vault-folder> open, the Tasks plugin enabled, and the Obsidian CLI
# enabled (Settings → General → Command line interface). For `… by function` queries, also enable
# JavaScript in Tasks' settings and set ENABLE_JS=1. Every `## Title` + ```tasks block in the note
# is compared. Set TODAY=YYYY-MM-DD to pin "today" on both sides. Prints IDENTICAL, or a unified
# diff (plugin = "-", VaultKit = "+").
set -euo pipefail
source "$(dirname "$0")/lib.sh"
vault="$(cd "$1" && pwd)"
note="$2"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

plugin_dump "$vault" "$note" "${TODAY:-}" > "$tmp/plugin.txt"
vaultkit_dump "$vault" "$note" "${TODAY:-}" > "$tmp/vaultkit.txt"

if diff -u --label "Tasks plugin" --label "VaultKit" "$tmp/plugin.txt" "$tmp/vaultkit.txt"; then
  echo "IDENTICAL"
fi
