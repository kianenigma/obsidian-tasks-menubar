import AppKit
import SwiftUI

/// Opens the Settings window in front of other apps (see `DockIcon` for why that takes work).
@MainActor
enum SettingsWindow {
    private static var closeObserver: NSObjectProtocol?

    static func open(_ openSettings: OpenSettingsAction) {
        DockIcon.closeTaskPanel()
        DockIcon.show(for: "settings")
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
                DockIcon.release("settings")
            }
        }
    }

    private static var settingsWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
    }
}
