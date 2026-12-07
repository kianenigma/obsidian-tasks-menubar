import Foundation

/// A task paired with where it lives in the vault. `VaultScanner` produces these across the whole
/// vault; `TasksQuery` matches against them (`path includes …`, `group by …`, etc.).
public struct IndexedTask: Equatable, Sendable, Identifiable {
    public let task: TaskItem
    /// Vault-relative path including filename, e.g. `🐮 RTM/🚨 ASAP.md`.
    public let path: String
    /// Nearest ATX heading above the task, if any.
    public let heading: String?
    public let lineNumber: Int
    /// The task's original markdown line, handed verbatim to the Tasks plugin's own parser.
    public let line: String

    public var id: String { "\(path):\(lineNumber)" }

    public var filename: String { (path as NSString).lastPathComponent }

    public var folder: String {
        let dir = (path as NSString).deletingLastPathComponent
        return dir.isEmpty ? "/" : dir
    }

    public init(task: TaskItem, path: String, heading: String?, lineNumber: Int, line: String = "") {
        self.line = line
        self.task = task
        self.path = path
        self.heading = heading
        self.lineNumber = lineNumber
    }
}
