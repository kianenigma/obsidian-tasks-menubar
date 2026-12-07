# Shared by compare.sh and snapshots.sh. Source it; don't run it.
#
# Both dumps print the same plain-text format: `## Title` per query, `  [group] name`,
# `    [x] description` and `  [error] message`. Tags are stripped from the plugin's output
# because the app shows them separately.

compare_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# plugin_dump <vault-folder> <note.md> [YYYY-MM-DD]
# Runs every query in the note through the real Tasks plugin in a running Obsidian.
plugin_dump() {
  local name today
  name="$(basename "$1")"
  today=null
  if [ -n "${3:-}" ]; then today="'$3'"; fi
  obsidian vault="$name" eval code="const FILE='$2'; const TODAY=$today; $(cat "$compare_dir/obsidian-dump.js")" \
    | sed '1s/^=> //' | sed -E 's/ #[^ ]+//g'
}

# vaultkit_dump <vault-folder> <note.md> [YYYY-MM-DD]
# The same note through VaultKit (what the app would show).
vaultkit_dump() {
  (cd "$compare_dir" && COMPACT=1 TODAY="${3:-}" swift run -q vaultkit-dump "$1" "$2" 2>/dev/null) \
    | grep -v -e '^# '
}
