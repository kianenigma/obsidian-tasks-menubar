import AppKit
import SwiftUI

/// The welcome guide's window. Shown by itself once, on first launch; Settings → General → Show
/// Welcome Guide and the empty panel open it again. Closing it, by Done or the close button,
/// counts as having seen it.
@MainActor
enum OnboardingWindow {
    private static var window: NSWindow?
    private static var closeObserver: NSObjectProtocol?

    static func show(model: MenuBarModel) {
        DockIcon.closeTaskPanel()
        DockIcon.show(for: "onboarding")
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = OnboardingView(model: model) { openPanel in
            Self.window?.close()
            // Show where the tasks live now, once the window is gone.
            if openPanel { DispatchQueue.main.async { PanelKeyboard.togglePanel() } }
        }
        let newWindow = NSWindow(contentViewController: NSHostingController(rootView: view))
        newWindow.title = "Welcome to Obsidian Tasks Menubar"
        newWindow.styleMask = [.titled, .closable, .fullSizeContentView]
        newWindow.titlebarAppearsTransparent = true
        newWindow.titleVisibility = .hidden
        newWindow.isMovableByWindowBackground = true
        newWindow.isReleasedWhenClosed = false
        newWindow.center()
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: newWindow, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
                closeObserver = nil
                Self.window = nil
                model.markOnboardingSeen()
                DockIcon.release("onboarding")
            }
        }
        Self.window = newWindow
        newWindow.makeKeyAndOrderFront(nil)
    }
}
