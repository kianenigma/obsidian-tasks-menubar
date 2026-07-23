import Foundation
import SwiftUI
import VaultKit

@MainActor
final class VaultListModel: ObservableObject {
    @Published var links: [VaultLink] = []
    @Published var lastError: String?

    let store = VaultLinkStore()
    let vaultStore = VaultStore()

    init() {
        links = store.load()
    }

    func reload() {
        links = store.load()
    }

    /// Link a new vault from a folder URL chosen via `.fileImporter`.
    /// Creates a security-scoped bookmark and persists the link if validation passes.
    func link(folderURL url: URL, useSecurityScope: Bool = true) {
        let started = useSecurityScope ? url.startAccessingSecurityScopedResource() : false
        defer { if started { url.stopAccessingSecurityScopedResource() } }

        let result = VaultValidator.validate(folder: url)
        guard result.isVault else {
            lastError = result.rejectionReason ?? "Selected folder isn't a valid Obsidian vault."
            return
        }

        let bookmark: Data
        do {
            bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            lastError = "Couldn't store a reference to that folder: \(error.localizedDescription)"
            return
        }

        let link = VaultLink(
            displayName: url.lastPathComponent,
            bookmark: bookmark,
            hasTasksPlugin: result.hasTasksPlugin
        )
        store.upsert(link)
        reload()
        lastError = nil
    }

    func unlink(_ link: VaultLink) {
        store.remove(id: link.id)
        reload()
    }
}
