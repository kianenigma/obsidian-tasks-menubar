#!/usr/bin/env bash
# Upload screenshots for a pull request and print the Markdown to paste into its description.
#
#   Tools/pr-screenshot.sh <folder> <image>...
#   Tools/pr-screenshot.sh keyboard-control panel.png filter.png
#
# The images are committed to the orphan `pr-screenshots` branch (never merged, so they don't
# bloat master) under <folder>/, and linked with `blob/...?raw=true` URLs, which GitHub renders
# for anyone who can see the (private) repository.
set -euo pipefail

if [[ $# -lt 2 ]]; then
    echo "usage: $0 <folder> <image>..." >&2
    exit 64
fi

folder=$1
shift
branch=pr-screenshots
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'git -C "$root" worktree remove --force "$work" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

if git -C "$root" fetch -q origin "$branch" 2>/dev/null; then
    git -C "$root" worktree add -q --detach "$work" FETCH_HEAD
else
    git -C "$root" worktree add -q --detach "$work"
    git -C "$work" checkout -q --orphan "$branch"
    git -C "$work" rm -rq --cached . >/dev/null
    git -C "$work" clean -fdxq
fi

mkdir -p "$work/$folder"
for image in "$@"; do
    cp "$image" "$work/$folder/"
done
git -C "$work" add "$folder"
git -C "$work" commit -qm "Screenshots for $folder"
git -C "$work" push -q origin "HEAD:refs/heads/$branch"

for image in "$@"; do
    name=$(basename "$image")
    echo "![${name%.*}](https://github.com/$repo/blob/$branch/$folder/$name?raw=true)"
done
