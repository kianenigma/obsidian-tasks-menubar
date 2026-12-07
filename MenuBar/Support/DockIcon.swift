import AppKit

/// The app is an accessory (`LSUIElement`) app with no Dock icon, and macOS won't bring an
/// accessory app's window in front of the active app. So while one of its windows (Settings, the
/// welcome guide) is open, the app becomes a regular app: it gets a Dock icon and can come to the
/// front. It goes back to being an accessory when the last of those windows closes.
@MainActor
enum DockIcon {
    private static var reasons = Set<String>()

    /// Shows the Dock icon and brings the app to the front while `reason` (a window) is open.
    static func show(for reason: String) {
        reasons.insert(reason)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The window for `reason` closed; hides the Dock icon when no other window needs it.
    static func release(_ reason: String) {
        reasons.remove(reason)
        if reasons.isEmpty { NSApp.setActivationPolicy(.accessory) }
    }

    /// Closes the task panel. It floats above normal windows and would cover the one being opened.
    static func closeTaskPanel() {
        for window in NSApp.windows where window.className.contains("MenuBarExtraWindow") {
            window.close()
        }
    }
}
