#!/usr/bin/env bash
# Diff VaultKit's query results against the real Obsidian Tasks plugin, query by query.
#
# Usage: Tools/compare/compare.sh <vault-folder> <note.md>
#
# Needs Obsidian running with <vault-folder> open, the Tasks plugin enabled, and the Obsidian CLI
# enabled (Settings → General → Command line interface). For `… by function` queries, also enable
# JavaScript in Tasks' settings. Every `## Title` + ```tasks block in the note is compared.
# Prints IDENTICAL, or a unified diff (plugin = "-", VaultKit = "+"). Tags are stripped from the
# plugin's output because the app shows them separately.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
vault="$(cd "$1" && pwd)"
note="$2"
name="$(basename "$vault")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

obsidian vault="$name" eval code="const FILE='$note'; $(cat "$here/obsidian-dump.js")" \
  | sed '1s/^=> //' | sed -E 's/ #[^ ]+//g' > "$tmp/plugin.txt"
(cd "$here" && COMPACT=1 swift run -q vaultkit-dump "$vault" "$note" 2>/dev/null) \
  | grep -v -e '^# ' > "$tmp/vaultkit.txt"

if diff -u --label "Tasks plugin" --label "VaultKit" "$tmp/plugin.txt" "$tmp/vaultkit.txt"; then
  echo "IDENTICAL"
fi
