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
    /// Notes with at least one ```` ```tasks ```` query block (dashboards).
    public var queryNotes: Set<String>
    /// The vault's Tasks plugin settings (its defaults when it has none). Task statuses in
    /// `tasks` already follow them.
    public var tasksPluginSettings: TasksPluginSettings

    public init(
        tasks: [IndexedTask] = [],
        files: [String] = [],
        frontmatter: [String: [String: FrontmatterValue]] = [:],
        inlineTags: [String: [String]] = [:],
        queryNotes: Set<String> = [],
        tasksPluginSettings: TasksPluginSettings = .defaults
    ) {
        self.tasks = tasks
        self.files = files
        self.frontmatter = frontmatter
        self.inlineTags = inlineTags
        self.queryNotes = queryNotes
        self.tasksPluginSettings = tasksPluginSettings
    }
}

extension VaultIndex {
    /// Records a note's path, frontmatter and inline tags (not its tasks).
    mutating func add(_ note: VaultScanner.ParsedNote) {
        files.append(note.path)
        if !note.frontmatter.isEmpty { frontmatter[note.path] = note.frontmatter }
        if !note.inlineTags.isEmpty { inlineTags[note.path] = note.inlineTags }
        if note.hasTaskQueries { queryNotes.insert(note.path) }
    }

    /// Forgets a note: its path, frontmatter and inline tags (not its tasks).
    mutating func remove(_ path: String) {
        files.removeAll { $0 == path }
        frontmatter[path] = nil
        inlineTags[path] = nil
        queryNotes.remove(path)
    }
}

/// Walks a vault folder and indexes every `.md` file. Hidden folders (like `.obsidian`) are
/// skipped. Runs off the main actor in the menu-bar app; cost is linear in the vault's size.
public enum VaultScanner {
    public static func index(root: URL) -> VaultIndex {
        let rootPath = root.standardizedFileURL.path
        var index = VaultIndex(tasksPluginSettings: TasksPluginSettings.load(vaultRoot: root))
        for url in markdownURLs(root: root) {
            let relative = relativePath(of: url, rootPath: rootPath)
            guard let note = parseNote(at: url, relative: relative, settings: index.tasksPluginSettings) else { continue }
            index.add(note)
            index.tasks.append(contentsOf: note.tasks)
        }
        index.files.sort()
        return index
    }

    /// Updates `index` for notes that changed on disk, re-reading only those notes instead of the
    /// whole vault. Each path is vault-relative and may be:
    /// - a note that was added or edited (re-parsed),
    /// - a note that was deleted or renamed away (dropped; a rename reports both old and new path),
    /// - a folder that appeared or disappeared (every note under it is re-read or dropped).
    /// Hidden paths (`.obsidian`, `.trash`, `.git`, …) and non-markdown files are ignored, as in
    /// `index(root:)`. A changed note keeps its tasks' place in `index.tasks`; new notes go last.
    public static func apply(changes paths: Set<String>, to index: VaultIndex, root: URL) -> VaultIndex {
        let rootPath = root.standardizedFileURL.path
        let fileManager = FileManager.default
        var reparse = Set<String>()
        var gone = Set<String>()

        for path in paths {
            let relative = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !relative.isEmpty, !isHidden(relative) else { continue }
            let url = root.appendingPathComponent(relative)
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
                if isDirectory.boolValue {
                    let present = Set(markdownURLs(root: url).map { relativePath(of: $0, rootPath: rootPath) })
                    reparse.formUnion(present)
                    gone.formUnion(index.files.filter { $0.hasPrefix(relative + "/") && !present.contains($0) })
                } else if isMarkdown(relative) {
                    reparse.insert(relative)
                }
            } else {
                if isMarkdown(relative) { gone.insert(relative) }
                gone.formUnion(index.files.filter { $0.hasPrefix(relative + "/") })
            }
        }
        guard !reparse.isEmpty || !gone.isEmpty else { return index }

        var parsed: [String: ParsedNote] = [:]
        for relative in reparse {
            if let note = parseNote(at: root.appendingPathComponent(relative), relative: relative, settings: index.tasksPluginSettings) {
                parsed[relative] = note
            } else {
                gone.insert(relative)   // unreadable right now (e.g. mid-write): drop until it changes again
            }
        }

        var result = index
        let touched = gone.union(parsed.keys)
        for path in touched { result.remove(path) }
        for note in parsed.values { result.add(note) }
        result.files.sort()

        // Swap each re-parsed note's tasks in where its old tasks were, keeping the rest in order.
        var tasks: [IndexedTask] = []
        tasks.reserveCapacity(index.tasks.count)
        var placed = Set<String>()
        for task in index.tasks {
            guard touched.contains(task.path) else {
                tasks.append(task)
                continue
            }
            if let note = parsed[task.path], placed.insert(task.path).inserted {
                tasks.append(contentsOf: note.tasks)
            }
        }
        for path in parsed.keys.sorted() where !placed.contains(path) {
            tasks.append(contentsOf: parsed[path]!.tasks)
        }
        result.tasks = tasks
        return result
    }

    /// True for paths `index(root:)` never reads: any component starting with `.`.
    public static func isHidden(_ relativePath: String) -> Bool {
        relativePath.split(separator: "/").contains { $0.hasPrefix(".") }
    }

    static func isMarkdown(_ path: String) -> Bool {
        (path as NSString).pathExtension.lowercased() == "md"
    }

    struct ParsedNote {
        let path: String
        let frontmatter: [String: FrontmatterValue]
        let inlineTags: [String]
        let tasks: [IndexedTask]
        let hasTaskQueries: Bool
    }

    private static func parseNote(at url: URL, relative: String, settings: TasksPluginSettings) -> ParsedNote? {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let document = MarkdownDocument(content: content)
        return ParsedNote(
            path: relative,
            frontmatter: Frontmatter.parse(content),
            inlineTags: document.inlineTags(),
            tasks: document.indexedTasks().compactMap { found in
                settings.task(found.task, line: found.line).map {
                    IndexedTask(
                        task: $0, path: relative, heading: found.heading,
                        lineNumber: found.lineNumber, line: found.line, nestingLevel: found.nestingLevel
                    )
                }
            },
            hasTaskQueries: !document.taskQueryBlocks().isEmpty
        )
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
