# Build with the full Xcode toolchain even when `xcode-select` points at the Command Line Tools.
export DEVELOPER_DIR := env_var_or_default("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")

project := "Taskbar.xcodeproj"
scheme := "Taskbar"
derived := "build/DerivedData"
app := derived + "/Build/Products/Debug/Taskbar for Obsidian.app"
release_app := derived + "/Build/Products/Release/Taskbar for Obsidian.app"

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
    killall "Taskbar for Obsidian" 2>/dev/null || true
    open "{{app}}"

# Build and launch against the bundled sample vault with ISOLATED preferences (your real config is never touched)
run-sample: build
    killall "Taskbar for Obsidian" 2>/dev/null || true
    TASKBAR_DEV_VAULT="{{justfile_directory()}}/SampleVault" "{{app}}/Contents/MacOS/Taskbar for Obsidian" &
    @echo "Launched against SampleVault (dev prefs: io.github.kianenigma.taskbar.dev)."

# Wipe the isolated dev preferences used by run-sample
reset-sample:
    defaults delete io.github.kianenigma.taskbar.dev 2>/dev/null || true
    @echo "Dev preferences cleared."

# Run the VaultKit test suite
test:
    cd VaultKit && swift test

# Build a Release .app and zip it into dist/ (ad-hoc signed, not notarized)
package: gen
    xcodebuild -project {{project}} -scheme {{scheme}} -configuration Release -destination 'platform=macOS' -derivedDataPath {{derived}} build
    mkdir -p dist
    rm -f "dist/Taskbar-for-Obsidian.zip"
    ditto -c -k --keepParent "{{release_app}}" "dist/Taskbar-for-Obsidian.zip"
    @echo "dist/Taskbar-for-Obsidian.zip"
