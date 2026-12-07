#!/usr/bin/env bash
# Snapshot test: VaultKit's results for the TestVault notes must match what the real Tasks plugin
# showed for them, recorded in TestVault/.expected/.
#
#   snapshots.sh check            Diff VaultKit against the snapshots (CI runs this; no Obsidian).
#   snapshots.sh record <vault>   Re-record the snapshots from Obsidian. <vault> must be open in
#                                 Obsidian and hold the same notes as TestVault/ (it can be a copy).
#
# Both sides run with "today" pinned to $TODAY, so the relative-date queries give the same
# results whatever day it is. TestVault's dates are written around that day.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
repo="$(cd "$compare_dir/../.." && pwd)"
test_vault="$repo/TestVault"
expected="$test_vault/.expected"
TODAY="${TODAY:-2026-12-07}"
notes=(Compare.md Dashboard.md Advanced.md)

case "${1:-}" in
  check)
    export ENABLE_JS=1
    (cd "$compare_dir" && swift build -q --product vaultkit-dump)
    failed=0
    for note in "${notes[@]}"; do
      if vaultkit_dump "$test_vault" "$note" "$TODAY" \
        | diff -u --label "Tasks plugin (TestVault/.expected/$note.txt)" --label "VaultKit" "$expected/$note.txt" -; then
        echo "ok   $note"
      else
        echo "FAIL $note: VaultKit no longer matches the recorded Tasks plugin output (see diff above)." >&2
        failed=1
      fi
    done
    exit "$failed"
    ;;
  record)
    vault="$(cd "${2:?usage: snapshots.sh record <vault-open-in-obsidian>}" && pwd)"
    if ! diff -rq -x .obsidian -x .expected -x _e2e "$test_vault" "$vault" >/dev/null; then
      echo "$vault differs from TestVault/. Copy TestVault's notes into it first:" >&2
      diff -rq -x .obsidian -x .expected -x _e2e "$test_vault" "$vault" >&2 || true
      exit 1
    fi
    mkdir -p "$expected"
    for note in "${notes[@]}"; do
      plugin_dump "$vault" "$note" "$TODAY" > "$expected/$note.txt"
      echo "recorded $note ($(grep -c '^    \[' "$expected/$note.txt") tasks)"
    done
    echo "Snapshots in TestVault/.expected/ were recorded with JavaScript queries enabled in Tasks' settings; check that it was on."
    ;;
  *)
    sed -n '2,10p' "$0" >&2
    exit 2
    ;;
esac
