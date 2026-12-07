import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Opens or closes the task panel from any app. ⌃⌥⌘T by default (rarely taken by other apps);
    /// change or clear it in Settings → General.
    static let togglePanel = Self("togglePanel", default: .init(.t, modifiers: [.control, .option, .command]))
}

/// The system-wide shortcut that opens the panel. KeyboardShortcuts registers it with Carbon's
/// `RegisterEventHotKey`, which needs no Accessibility permission or entitlement.
@MainActor
enum GlobalShortcut {
    static func install() {
        KeyboardShortcuts.onKeyUp(for: .togglePanel) {
            PanelKeyboard.togglePanel()
        }
    }
}
