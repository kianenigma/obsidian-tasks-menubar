// swift-tools-version: 5.9
import PackageDescription

// `vaultkit-dump`: prints what the menu-bar app would show for a note, using VaultKit directly.
// Used by compare.sh to diff VaultKit against the real Tasks plugin running inside Obsidian.
let package = Package(
    name: "compare",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../VaultKit")],
    targets: [
        .executableTarget(name: "vaultkit-dump", dependencies: ["VaultKit"]),
        .executableTarget(name: "perf", dependencies: ["VaultKit"]),
    ]
)
