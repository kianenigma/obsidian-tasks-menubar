// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VaultKit",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "VaultKit", targets: ["VaultKit"])
    ],
    targets: [
        .target(name: "VaultKit", resources: [.copy("Resources/tasks-engine.js")]),
        .testTarget(name: "VaultKitTests", dependencies: ["VaultKit"])
    ]
)
