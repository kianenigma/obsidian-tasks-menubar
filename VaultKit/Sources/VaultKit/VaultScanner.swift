import Foundation

/// Everything the app needs from one pass over the vault: every task (with its original line),
/// every note's path, and each note's frontmatter. Query blocks resolve against this.
public struct VaultIndex: Equatable, Sendable {
    public var tasks: [IndexedTask]
    /// Vault-relative paths of all markdown notes, sorted.
    public var files: [String]
    /// Frontmatter by vault-relative path; notes without frontmatter are absent.
    public var frontmatter: [String: [String: FrontmatterValue]]
    /// Inline `#tags` in each note's body (Obsidian counts these as the note's tags too).
    public var inlineTags: [String: [String]]

    public init(
        tasks: [IndexedTask] = [],
        files: [String] = [],
        frontmatter: [String: [String: FrontmatterValue]] = [:],
        inlineTags: [String: [String]] = [:]
    ) {
        self.tasks = tasks
        self.files = files
        self.frontmatter = frontmatter
        self.inlineTags = inlineTags
    }
}

/// Walks a vault folder and indexes every `.md` file. Hidden folders (like `.obsidian`) are
/// skipped. Runs off the main actor in the menu-bar app; cost is linear in the vault's size.
public enum VaultScanner {
    public static func index(root: URL) -> VaultIndex {
        let rootPath = root.standardizedFileURL.path
        var index = VaultIndex()
        for url in markdownURLs(root: root) {
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let relative = relativePath(of: url, rootPath: rootPath)
            index.files.append(relative)
            let frontmatter = Frontmatter.parse(content)
            if !frontmatter.isEmpty { index.frontmatter[relative] = frontmatter }
            let document = MarkdownDocument(content: content)
            let tags = document.inlineTags()
            if !tags.isEmpty { index.inlineTags[relative] = tags }
            for entry in document.indexedTasks() {
                index.tasks.append(IndexedTask(
                    task: entry.task,
                    path: relative,
                    heading: entry.heading,
                    lineNumber: entry.lineNumber,
                    line: entry.line
                ))
            }
        }
        index.files.sort()
        return index
    }

    /// Every task in the vault (convenience over `index(root:)`).
    public static func scan(root: URL) -> [IndexedTask] { index(root: root).tasks }

    /// Vault-relative paths of every markdown note, sorted.
    public static func markdownFiles(root: URL) -> [String] {
        let rootPath = root.standardizedFileURL.path
        return markdownURLs(root: root).map { relativePath(of: $0, rootPath: rootPath) }.sorted()
    }

    private static func markdownURLs(root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: []
        ) else { return [] }
        var out: [URL] = []
        for case let url as URL in enumerator {
            if url.lastPathComponent.hasPrefix(".") {
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            if url.pathExtension.lowercased() == "md" { out.append(url) }
        }
        return out
    }

    private static func relativePath(of url: URL, rootPath: String) -> String {
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(rootPath + "/") else { return url.lastPathComponent }
        return String(full.dropFirst(rootPath.count + 1))
    }
}
