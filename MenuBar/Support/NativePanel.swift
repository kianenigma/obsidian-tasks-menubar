import AppKit
import UniformTypeIdentifiers

/// Reliable native open/save panels for a menu-bar (accessory) app.
///
/// A `MenuBarExtra(.window)` popover resigns key the moment a panel appears, which dismisses the
/// popover and tears down the SwiftUI view. Driving pickers through a `.fileImporter` binding
/// therefore leaves the binding stuck (the picker "vanishes" and never re-presents), and a nested
/// `runModal()` fights the teardown. Instead: activate the app, present non-modally with `begin`,
/// and route the URL straight to a completion handler — no SwiftUI state to get stuck.
enum NativePanel {
    static func chooseFolder(completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        present(panel, completion: completion)
    }

    static func openJSON(completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        present(panel, completion: completion)
    }

    static func saveJSON(named name: String, completion: @escaping (URL) -> Void) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [.json]
        present(panel, completion: completion)
    }

    // NSOpenPanel is an NSSavePanel subclass, so this presents both. `begin` reports back on the
    // main queue, so touching the model/@State from the completion is safe.
    private static func present(_ panel: NSSavePanel, completion: @escaping (URL) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        panel.level = .modalPanel
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }
}
