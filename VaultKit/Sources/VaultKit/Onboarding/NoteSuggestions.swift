import Foundation

/// A note the welcome guide offers to add as a tab.
public struct NoteSuggestion: Equatable, Sendable {
    /// Vault-relative path, e.g. `Dashboard.md`.
    public let path: String
    /// Open (not done, not cancelled) tasks written in the note.
    public let openTasks: Int
    /// The note has ```` ```tasks ```` query blocks, like a dashboard.
    public let hasQueries: Bool

    public init(path: String, openTasks: Int, hasQueries: Bool) {
        self.path = path
        self.openTasks = openTasks
        self.hasQueries = hasQueries
    }
}

public extension VaultIndex {
    /// Notes worth showing as a tab, best first: notes with `tasks` queries (dashboards), then
    /// notes with the most open tasks. Ties go by path. Notes with neither are left out.
    func suggestedNotes(limit: Int = 5) -> [NoteSuggestion] {
        var open: [String: Int] = [:]
        for indexed in tasks where indexed.task.isActionable {
            open[indexed.path, default: 0] += 1
        }
        let candidates = Set(open.keys).union(queryNotes).filter { files.contains($0) }
        let suggestions = candidates.map {
            NoteSuggestion(path: $0, openTasks: open[$0] ?? 0, hasQueries: queryNotes.contains($0))
        }
        return Array(suggestions.sorted { a, b in
            if a.hasQueries != b.hasQueries { return a.hasQueries }
            if a.openTasks != b.openTasks { return a.openTasks > b.openTasks }
            return a.path.localizedStandardCompare(b.path) == .orderedAscending
        }.prefix(limit))
    }
}
