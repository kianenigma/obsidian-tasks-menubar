import AppKit

/// Shown when a task is clicked but Obsidian has no vault containing its note. Sending Obsidian a
/// link anyway only gets its "vault not found" error, which doesn't say what to do.
@MainActor
enum NotInObsidianAlert {
    static func show(vaultPath: String, note: String) {
        let folder = (vaultPath as NSString).lastPathComponent
        let noteURL = URL(fileURLWithPath: vaultPath).appendingPathComponent(note)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Obsidian doesn't know the folder “\(folder)”"
        alert.informativeText = """
            Obsidian can only open notes in vaults it has opened, and “\(folder)” isn't one of them \
            (or inside one). In Obsidian, choose Open folder as vault and pick \(vaultPath), or \
            point this app at the vault Obsidian already uses in Settings → General.
            """
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Show Note in Finder")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([noteURL])
        }
    }
}
