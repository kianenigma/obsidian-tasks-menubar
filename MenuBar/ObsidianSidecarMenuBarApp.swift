import SwiftUI

/// Menu-bar-only macOS app (`LSUIElement`). A first, non-sandboxed cut of the Sidecar
/// "glance at your tasks from the desktop" idea: it reads the bundled sample vault via VaultKit
/// and lists actionable tasks in a menu-bar panel.
///
/// Deliberately requires **no App Group, no entitlements, and no Apple Developer account** —
/// a non-sandboxed macOS app has full file access and runs fine ad-hoc ("Sign to Run Locally").
@main
struct ObsidianSidecarMenuBarApp: App {
    @StateObject private var model = MenuBarModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            Image(systemName: "checklist")
        }
        .menuBarExtraStyle(.window)
    }
}
