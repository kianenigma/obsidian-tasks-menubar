import Foundation
import SwiftUI
import VaultKit

/// Where a "compose new task" action wants to land. Carried via deeplink params or constructed in-app.
struct ComposeRequest: Identifiable, Hashable {
    let id = UUID()
    let vaultID: UUID
    let relativePath: String
    let heading: String?
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var pendingCompose: ComposeRequest?

    /// Parse `obsidian-sidecar://compose?vault=<uuid>&file=<percent-encoded>&heading=<percent-encoded>`.
    func handle(url: URL) {
        guard url.scheme == "obsidian-sidecar", url.host == "compose" else { return }
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let items = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        guard let vaultStr = items["vault"], let vaultID = UUID(uuidString: vaultStr),
              let file = items["file"], !file.isEmpty else { return }
        pendingCompose = ComposeRequest(
            vaultID: vaultID,
            relativePath: file,
            heading: items["heading"].flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    static func composeURL(vaultID: UUID, file: String, heading: String?) -> URL {
        DeeplinkURL.compose(vaultID: vaultID, relativePath: file, heading: heading)
    }
}
