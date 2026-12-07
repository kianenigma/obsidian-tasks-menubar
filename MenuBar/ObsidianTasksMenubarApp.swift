import SwiftUI

/// Obsidian Tasks Menubar — a menu-bar-only macOS app (`LSUIElement`) for glancing at the tasks in
/// an Obsidian vault without opening Obsidian. Read-only: it never writes to the vault.
///
/// Requires **no App Group, no entitlements, and no Apple Developer account** — a non-sandboxed
/// macOS app has full file access and runs fine ad-hoc signed ("Sign to Run Locally").
@main
struct ObsidianTasksMenubarApp: App {
    @StateObject private var model = MenuBarModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            Image(systemName: "checklist")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
