import Foundation

/// A task paired with where it lives in the vault. `VaultScanner` produces these across the whole
/// vault; the Tasks plugin engine resolves query blocks against them.
public struct IndexedTask: Equatable, Sendable, Identifiable {
    public let task: TaskItem
    /// Vault-relative path including filename, e.g. `🐮 RTM/🚨 ASAP.md`.
    public let path: String
    /// Nearest ATX heading above the task, if any.
    public let heading: String?
    public let lineNumber: Int
    /// The task's original markdown line, handed verbatim to the Tasks plugin's own parser.
    public let line: String
    /// How deeply the task's list item is nested in its note (0 = top level, 1 = a subtask, …).
    public let nestingLevel: Int

    public var id: String { "\(path):\(lineNumber)" }

    /// The task's markdown line without its indentation or blockquote/callout `>` markers, for
    /// copying: `- [ ] Call Sam 📅 2026-12-08`. Rebuilt from the parsed task when the original
    /// line isn't known.
    public var markdownLine: String {
        let trimmed = line.drop { $0 == " " || $0 == "\t" || $0 == ">" }
        return trimmed.isEmpty ? TaskRenderer.render(task) : String(trimmed)
    }

    public var filename: String { (path as NSString).lastPathComponent }

    public var folder: String {
        let dir = (path as NSString).deletingLastPathComponent
        return dir.isEmpty ? "/" : dir
    }

    public init(
        task: TaskItem,
        path: String,
        heading: String?,
        lineNumber: Int,
        line: String = "",
        nestingLevel: Int = 0
    ) {
        self.line = line
        self.nestingLevel = nestingLevel
        self.task = task
        self.path = path
        self.heading = heading
        self.lineNumber = lineNumber
    }
}
