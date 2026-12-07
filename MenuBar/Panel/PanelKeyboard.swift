import AppKit
import SwiftUI
import VaultKit

/// Keyboard control of the task panel, and its quick filter.
///
/// | Key        | Action                                               |
/// |------------|------------------------------------------------------|
/// | ↑ / ↓      | Move the highlight through task rows                 |
/// | ↩          | Open the highlighted task in Obsidian                |
/// | ⌘1 – ⌘9    | Switch to tab 1–9                                    |
/// | ⌘F         | Show the filter field                                |
/// | ⌘R         | Refresh                                              |
/// | ⌘,         | Settings                                             |
/// | Esc        | Clear the filter, then hide it, then close the panel |
///
/// A global shortcut (⌃⌥⌘T by default, see `GlobalShortcut`) opens and closes the panel from
/// any app.
///
/// The panel is a `MenuBarExtra` window of an accessory app; typed keys used to go to the app in
/// front (e.g. Obsidian). Opening the panel now makes it the key window. It's a non-activating
/// panel, so it gets the keys while the app in front stays active, and that app has the keyboard
/// back as soon as the panel closes. (Activating this app instead would leave it active, with no
/// window, after the panel closes.) A local key monitor handles the shortcuts while the panel is
/// open; it needs no Accessibility permission.
@MainActor
final class PanelKeyboard: ObservableObject {
    /// Index into `rows` of the highlighted task, if any.
    @Published var highlighted: Int?
    @Published var filterText = "" {
        didSet {
            // Typing a filter highlights the first match, so ↩ opens it (like Spotlight).
            if filterText != oldValue { highlighted = filterText.isEmpty ? nil : 0 }
        }
    }
    @Published private(set) var showsFilter = false
    /// Bumped when the filter field should take focus (⌘F).
    @Published private(set) var focusFilterRequest = 0
    /// Bumped when the highlight moved by keyboard, so the list scrolls it into view. (Moving
    /// it with the mouse doesn't scroll: the row is already under the pointer.)
    @Published private(set) var scrollRequest = 0

    var openSettings: () -> Void = {}

    private let model: MenuBarModel
    private var monitor: Any?

    init(model: MenuBarModel) {
        self.model = model
    }

    /// The rows on screen: the tab's list narrowed by the filter.
    var items: [TaskListItem] { TaskListFilter.apply(filterText, to: model.renderItems) }

    // MARK: - Panel lifecycle

    func panelOpened() {
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = event.window, Self.isPanel(window) else { return event }
                return MainActor.assumeIsolated { self.handle(event) } ? nil : event
            }
        }
        // The window may not be on screen yet when the panel's view appears.
        DispatchQueue.main.async {
            Self.panelWindow?.makeKeyAndOrderFront(nil)
        }
    }

    func panelClosed() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        // Every open starts fresh.
        filterText = ""
        showsFilter = false
        highlighted = nil
    }

    func tabChanged() {
        highlighted = filterText.isEmpty ? nil : 0
    }

    /// ⌘F, or the Filter button: shows the filter field and puts the cursor in it.
    func showFilter() {
        showsFilter = true
        focusFilterRequest += 1
    }

    /// The Filter button: shows the field, or hides and clears it.
    func toggleFilter() {
        if showsFilter {
            filterText = ""
            showsFilter = false
        } else {
            showFilter()
        }
    }

    func hover(_ row: Int) {
        if highlighted != row { highlighted = row }
    }

    // MARK: - Keys

    /// Handles a key press in the panel. Returns false for keys it leaves alone (typing in the
    /// filter field, ⌘C, …).
    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if modifiers == .command {
            if let digit = Int(key), (1...9).contains(digit) {
                selectTab(digit - 1)
                return true
            }
            switch key {
            case "f":
                showFilter()
                return true
            case "r":
                model.refresh()
                return true
            case ",":
                openSettings()
                return true
            default:
                return false
            }
        }
        guard modifiers.subtracting(.shift).isEmpty else { return false }

        switch event.keyCode {
        case Key.down:
            move(by: 1)
            return true
        case Key.up:
            move(by: -1)
            return true
        case Key.return, Key.enter:
            return openHighlighted()
        case Key.escape:
            escape()
            return true
        default:
            return false
        }
    }

    private enum Key {
        static let `return`: UInt16 = 36
        static let enter: UInt16 = 76
        static let escape: UInt16 = 53
        static let down: UInt16 = 125
        static let up: UInt16 = 126
    }

    private func move(by step: Int) {
        let count = items.taskRows.count
        guard count > 0 else {
            highlighted = nil
            return
        }
        if let current = highlighted, current < count {
            highlighted = min(max(current + step, 0), count - 1)
        } else {
            highlighted = step > 0 ? 0 : count - 1
        }
        scrollRequest += 1
    }

    private func openHighlighted() -> Bool {
        let rows = items.taskRows
        guard let index = highlighted, rows.indices.contains(index) else { return false }
        model.openInObsidian(rows[index].path)
        return true
    }

    private func selectTab(_ index: Int) {
        guard model.presets.indices.contains(index) else { return }
        model.selectPreset(model.presets[index].id)
    }

    private func escape() {
        if !filterText.isEmpty {
            filterText = ""
        } else if showsFilter {
            showsFilter = false
        } else {
            Self.closePanel()
        }
    }

    // MARK: - The panel window

    static func isPanel(_ window: NSWindow) -> Bool {
        window.className.contains("MenuBarExtraWindow")
    }

    static var panelWindow: NSWindow? {
        NSApp.windows.first { isPanel($0) && $0.isVisible }
    }

    /// Closes the panel the way clicking the menu-bar icon does. Closing the window directly
    /// leaves SwiftUI thinking the panel is still open, so the next click on the icon would do
    /// nothing.
    static func closePanel() {
        if let button = statusItemButton {
            button.performClick(nil)
        } else {
            panelWindow?.close()
        }
    }

    /// Opens the panel, or closes it if it's open: what clicking the menu-bar icon does. Used by
    /// the global shortcut.
    static func togglePanel() {
        statusItemButton?.performClick(nil)
    }

    /// The menu-bar icon's button (SwiftUI creates the status item; it isn't exposed).
    private static var statusItemButton: NSStatusBarButton? {
        func find(in view: NSView) -> NSStatusBarButton? {
            if let button = view as? NSStatusBarButton { return button }
            for subview in view.subviews {
                if let button = find(in: subview) { return button }
            }
            return nil
        }
        for window in NSApp.windows where window.className.contains("NSStatusBarWindow") {
            if let view = window.contentView, let button = find(in: view) { return button }
        }
        return nil
    }
}
