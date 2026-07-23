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

# Build the macOS menu bar app
build-mac:
    xcodebuild -project ObsidianSidecar.xcodeproj -scheme ObsidianSidecarMenuBar -destination 'platform=macOS' build

# Regenerate the Xcode project from project.yml
gen:
    xcodegen generate

# Run the VaultKit test suite
test:
    cd VaultKit && swift test
