import AppKit
import SwiftUI

/// Opens the Settings window in front of other apps.
///
/// The app is an accessory (`LSUIElement`) app, and macOS won't bring an accessory app's window in
/// front of the active app: `openSettings()` alone leaves Settings behind whatever was frontmost.
/// So while Settings is open the app becomes a regular app (it gets a Dock icon and can be
/// activated), and goes back to being an accessory when the window closes.
@MainActor
enum SettingsWindow {
    private static var closeObserver: NSObjectProtocol?

    static func open(_ openSettings: OpenSettingsAction) {
        // The task panel floats above normal windows; close it so it doesn't cover Settings.
        for window in NSApp.windows where window.className.contains("MenuBarExtraWindow") {
            window.close()
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
        // The window may only exist after `openSettings` returns; finish on the next pass.
        DispatchQueue.main.async {
            guard let window = settingsWindow else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            watchForClose(window)
        }
    }

    private static func watchForClose(_ window: NSWindow) {
        guard closeObserver == nil else { return }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
                closeObserver = nil
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    private static var settingsWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
    }
}
