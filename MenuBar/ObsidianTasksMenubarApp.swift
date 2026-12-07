import SwiftUI

/// Obsidian Tasks Menubar — a menu-bar-only macOS app (`LSUIElement`) for glancing at the tasks in
/// an Obsidian vault without opening Obsidian. Read-only: it never writes to the vault.
///
/// Requires **no App Group, no entitlements, and no Apple Developer account** — a non-sandboxed
/// macOS app has full file access and runs fine ad-hoc signed ("Sign to Run Locally").
@main
struct ObsidianTasksMenubarApp: App {
    @StateObject private var model = MenuBarModel()

    init() {
        GlobalShortcut.install()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}

/// The menu-bar item: the checklist symbol (a template image, so it follows light and dark menu
/// bars) and, when turned on in Settings, how many open tasks are overdue or due today.
private struct MenuBarLabel: View {
    @ObservedObject var model: MenuBarModel

    var body: some View {
        if model.showsDueCountInMenuBar, model.dueCount > 0 {
            HStack(spacing: 3) {
                Image(systemName: "checklist")
                Text("\(model.dueCount)").monospacedDigit()
            }
            .accessibilityLabel("Obsidian Tasks, \(model.dueCount) overdue or due today")
        } else {
            Image(systemName: "checklist")
                .accessibilityLabel("Obsidian Tasks")
        }
    }
}
