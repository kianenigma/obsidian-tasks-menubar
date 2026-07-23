import Foundation

/// Identifies a vault the user has linked. The bookmark lets us reopen the folder URL across launches
/// (security-scoped on iOS so the document picker grant survives app restarts).
public struct VaultLink: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var displayName: String
    public var bookmark: Data
    public var hasTasksPlugin: Bool
    public var addedAt: Date

    public init(id: UUID = UUID(), displayName: String, bookmark: Data, hasTasksPlugin: Bool, addedAt: Date = Date()) {
        self.id = id
        self.displayName = displayName
        self.bookmark = bookmark
        self.hasTasksPlugin = hasTasksPlugin
        self.addedAt = addedAt
    }
}

/// Persists `VaultLink`s in App Group UserDefaults so the widget extension can read them.
public struct VaultLinkStore: Sendable {
    public static let appGroup = "group.io.parity.obsidian-sidecar"
    private static let key = "vaultLinks.v1"

    private let defaults: UserDefaults

    public init(suiteName: String = VaultLinkStore.appGroup) {
        // Falls back to standard defaults if the App Group isn't entitled (e.g. unit tests).
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func load() -> [VaultLink] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([VaultLink].self, from: data)) ?? []
    }

    public func save(_ links: [VaultLink]) {
        guard let data = try? JSONEncoder().encode(links) else { return }
        defaults.set(data, forKey: Self.key)
    }

    public func upsert(_ link: VaultLink) {
        var links = load()
        if let i = links.firstIndex(where: { $0.id == link.id }) {
            links[i] = link
        } else {
            links.append(link)
        }
        save(links)
    }

    public func remove(id: UUID) {
        var links = load()
        links.removeAll { $0.id == id }
        save(links)
    }
}
