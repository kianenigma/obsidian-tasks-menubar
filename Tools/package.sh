#!/usr/bin/env bash
# Build the Release app (universal, ad-hoc signed, not notarized) and package it into dist/:
#
#   dist/obsidian-tasks-menubar.zip   the .app, zipped with ditto (keeps the signature)
#   dist/obsidian-tasks-menubar.dmg   the .app next to an Applications shortcut
#   dist/SHA256SUMS.txt               checksums of both
#
#   Tools/package.sh                  version and build number from project.yml
#   Tools/package.sh 0.2.0            CFBundleShortVersionString 0.2.0, build = commit count
#   Tools/package.sh 0.2.0 57         … and an explicit build number
#
# `just package` and the release workflow (.github/workflows/release.yml) both run this.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

version=${1:-}
build=${2:-}
project=obsidian-tasks-menubar.xcodeproj
scheme=obsidian-tasks-menubar
derived=build/DerivedData
app="$derived/Build/Products/Release/Obsidian Tasks Menubar.app"
name=obsidian-tasks-menubar

overrides=()
if [[ -n $version ]]; then
    if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "version must look like 1.2.3, got '$version'" >&2
        exit 64
    fi
    # Monotonic and the same for a given commit, so a rebuilt tag gets the same number.
    build=${build:-$(git rev-list --count HEAD)}
    overrides+=("MARKETING_VERSION=$version")
fi
if [[ -n $build ]]; then
    overrides+=("CURRENT_PROJECT_VERSION=$build")
fi

xcodegen generate
rm -rf "$app"
# generic/platform=macOS builds both arm64 and x86_64 (a plain platform=macOS builds only the
# host's architecture).
xcodebuild -project "$project" -scheme "$scheme" -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    ${overrides[@]+"${overrides[@]}"} build

codesign --verify --deep --strict "$app"
echo "Built $(defaults read "$root/$app/Contents/Info" CFBundleShortVersionString)" \
    "($(defaults read "$root/$app/Contents/Info" CFBundleVersion)):" \
    "$(lipo -archs "$app/Contents/MacOS/Obsidian Tasks Menubar")"

mkdir -p dist
rm -f "dist/$name.zip" "dist/$name.dmg" dist/SHA256SUMS.txt
ditto -c -k --keepParent "$app" "dist/$name.zip"

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/$(basename "$app")"
ln -s /Applications "$staging/Applications"
# hdiutil now and then fails with "Resource busy" on CI runners; try a few times.
for attempt in 1 2 3; do
    if hdiutil create -volname "Obsidian Tasks Menubar" -srcfolder "$staging" -ov \
        -format UDZO "dist/$name.dmg"; then
        break
    fi
    [[ $attempt == 3 ]] && exit 1
    sleep 5
done

(cd dist && shasum -a 256 "$name.zip" "$name.dmg" > SHA256SUMS.txt)
ls -l dist/
