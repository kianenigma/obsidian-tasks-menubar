# Build with the full Xcode toolchain even when `xcode-select` points at the Command Line Tools.
export DEVELOPER_DIR := env_var_or_default("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")

project := "obsidian-tasks-menubar.xcodeproj"
scheme := "obsidian-tasks-menubar"
derived := "build/DerivedData"
app := derived + "/Build/Products/Debug/Obsidian Tasks Menubar.app"
release_app := derived + "/Build/Products/Release/Obsidian Tasks Menubar.app"

# List available recipes
default:
    @just --list

# Regenerate the Xcode project from project.yml
gen:
    xcodegen generate

# Build the app (Debug)
build: gen
    xcodebuild -project {{project}} -scheme {{scheme}} -configuration Debug -destination 'platform=macOS' -derivedDataPath {{derived}} build

# Build and launch the app against your real vault/config
run: build
    killall "Obsidian Tasks Menubar" 2>/dev/null || true
    open "{{app}}"

# Build and launch against the bundled sample vault with ISOLATED preferences (your real config is never touched)
run-sample: build
    killall "Obsidian Tasks Menubar" 2>/dev/null || true
    open -n --env MENUBAR_DEV_VAULT="{{justfile_directory()}}/SampleVault" "{{app}}"
    @echo "Launched against SampleVault (dev prefs: io.github.kianenigma.obsidian-tasks-menubar.dev)."

# Wipe the isolated dev preferences used by run-sample
reset-sample:
    defaults delete io.github.kianenigma.obsidian-tasks-menubar.dev 2>/dev/null || true
    @echo "Dev preferences cleared."

# Run the VaultKit test suite
test:
    cd VaultKit && swift test

# Build a Release .app and zip it into dist/ (ad-hoc signed, not notarized)
package: gen
    xcodebuild -project {{project}} -scheme {{scheme}} -configuration Release -destination 'platform=macOS' -derivedDataPath {{derived}} build
    mkdir -p dist
    rm -f "dist/obsidian-tasks-menubar.zip"
    ditto -c -k --keepParent "{{release_app}}" "dist/obsidian-tasks-menubar.zip"
    @echo "dist/obsidian-tasks-menubar.zip"

# Diff VaultKit against the real Tasks plugin in a running Obsidian (see Tools/compare/compare.sh)
compare vault note:
    Tools/compare/compare.sh "{{vault}}" "{{note}}"

# Check VaultKit against the recorded Tasks plugin output in TestVault/.expected (what CI runs)
check-snapshots:
    Tools/compare/snapshots.sh check

# Re-record TestVault/.expected from the real Tasks plugin (needs TestVault open in Obsidian; see README)
snapshot:
    Tools/compare/snapshots.sh record

# Install the Tasks plugin into TestVault/ at the version the bundled engine is built from, so Obsidian can open it
test-vault:
    #!/usr/bin/env bash
    set -euo pipefail
    version=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' TasksEngine/upstream/manifest.json)
    dir=TestVault/.obsidian/plugins/obsidian-tasks-plugin
    for file in main.js styles.css manifest.json; do
        curl -fsSL -o "$dir/$file" "https://github.com/obsidian-tasks-group/obsidian-tasks/releases/download/$version/$file"
    done
    echo "Tasks $version installed in $dir. In Obsidian: Open folder as vault → $(pwd)/TestVault"

# Render the app icon set (MenuBar/Assets.xcassets) from Design/AppIcon/AppIcon.svg
icon:
    swift Tools/icon/render.swift "{{justfile_directory()}}"

# Rebuild the bundled Tasks plugin query engine (needs Node; source is the TasksEngine/upstream submodule)
engine:
    git submodule update --init TasksEngine/upstream
    cd TasksEngine && npm ci && npm run build
