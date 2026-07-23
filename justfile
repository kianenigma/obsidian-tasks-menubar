sim := "iPhone 17"
bundle_id := "io.parity.obsidian-sidecar"

# Build, install, and launch the app in the simulator
run: build
    xcrun simctl boot "{{sim}}" 2>/dev/null || true
    open -a Simulator
    xcrun simctl install "{{sim}}" ~/Library/Developer/Xcode/DerivedData/ObsidianSidecar-*/Build/Products/Debug-iphonesimulator/ObsidianSidecar.app
    xcrun simctl launch "{{sim}}" {{bundle_id}}

# Build for the simulator
build:
    xcodebuild -project ObsidianSidecar.xcodeproj -scheme ObsidianSidecar -destination 'platform=iOS Simulator,name={{sim}}' build

# Build and launch the macOS menu bar app
run-mac: build-mac
    open ~/Library/Developer/Xcode/DerivedData/ObsidianSidecar-*/Build/Products/Debug/ObsidianSidecarMenuBar.app

# Build and launch the menu bar app against the bundled sample vault, using an ISOLATED
# preferences suite so your real config is never touched. First launch seeds one tab; add more.
run-mac-sample: build-mac
    #!/usr/bin/env bash
    set -euo pipefail
    APP=$(ls -d ~/Library/Developer/Xcode/DerivedData/ObsidianSidecar-*/Build/Products/Debug/ObsidianSidecarMenuBar.app | head -1)
    killall ObsidianSidecarMenuBar 2>/dev/null || true
    SIDECAR_DEV_VAULT="$(pwd)/App/Resources/SampleVault" "$APP/Contents/MacOS/ObsidianSidecarMenuBar" &
    echo "Launched menu-bar app against the sample vault (dev prefs: io.parity.obsidian-sidecar.menubar.dev)."

# Wipe the isolated dev preferences suite used by run-mac-sample
reset-mac-sample:
    defaults delete io.parity.obsidian-sidecar.menubar.dev 2>/dev/null || true
    @echo "Dev preferences cleared."

# Build the macOS menu bar app
build-mac:
    xcodebuild -project ObsidianSidecar.xcodeproj -scheme ObsidianSidecarMenuBar -destination 'platform=macOS' build

# Regenerate the Xcode project from project.yml
gen:
    xcodegen generate

# Run the VaultKit test suite
test:
    cd VaultKit && swift test
