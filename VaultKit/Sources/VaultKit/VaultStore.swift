import Foundation

public enum VaultStoreError: Error, LocalizedError {
    case bookmarkResolutionFailed
    case securityScopeAccessDenied
    case fileNotFound(String)
    case readFailed(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .bookmarkResolutionFailed:   return "Could not resolve the saved vault bookmark."
        case .securityScopeAccessDenied:  return "iOS denied access to the vault folder."
        case .fileNotFound(let p):        return "File not found: \(p)"
        case .readFailed(let p):          return "Failed to read file: \(p)"
        case .writeFailed(let p):         return "Failed to write file: \(p)"
        }
    }
}

public struct VaultFile: Equatable, Hashable, Identifiable, Sendable {
    public let relativePath: String   // e.g. "Projects/Sidecar.md"
    public var id: String { relativePath }

    public var displayName: String {
        (relativePath as NSString).lastPathComponent
    }
}

/// Reads and mutates vault files. Wraps security-scoped bookmark resolution and `NSFileCoordinator`
/// so iCloud-Drive-backed vaults stay consistent.
public actor VaultStore {
    public init() {}

    /// Resolves a vault's bookmark to a folder URL. Caller must call `endAccessing` when done if `started == true`.
    public func resolve(link: VaultLink) throws -> (url: URL, started: Bool) {
        var isStale = false
        let url: URL
        do {
            url = try URL(
                resolvingBookmarkData: link.bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
        } catch {
            throw VaultStoreError.bookmarkResolutionFailed
        }
        let started = url.startAccessingSecurityScopedResource()
        return (url, started)
    }

    public func endAccessing(url: URL, started: Bool) {
        if started { url.stopAccessingSecurityScopedResource() }
    }

    /// All markdown files in the vault, relative paths from the vault root.
    /// `.obsidian/` and other dotfiles are excluded.
    public func listMarkdownFiles(in link: VaultLink) throws -> [VaultFile] {
        let (root, started) = try resolve(link: link)
        defer { endAccessing(url: root, started: started) }

        var results: [VaultFile] = []
        let rootPath = root.standardizedFileURL.path
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [],
            errorHandler: nil
        ) else { return [] }

        for case let item as URL in enumerator {
            let name = item.lastPathComponent
            if name.hasPrefix(".") {
                if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard item.pathExtension.lowercased() == "md" else { continue }
            let full = item.standardizedFileURL.path
            let relative = full.hasPrefix(rootPath + "/") ? String(full.dropFirst(rootPath.count + 1)) : full
            results.append(VaultFile(relativePath: relative))
        }
        return results.sorted { $0.relativePath < $1.relativePath }
    }

    public func readFile(in link: VaultLink, relativePath: String) throws -> String {
        let (root, started) = try resolve(link: link)
        defer { endAccessing(url: root, started: started) }
        let url = root.appendingPathComponent(relativePath)
        return try coordinatedRead(at: url)
    }

    /// Insert a task line at the top of the file (or the top of the given heading's section).
    /// Creates the file (and heading) if missing. Returns the rendered task line.
    /// The caller is responsible for triggering widget reloads.
    @discardableResult
    public func addTask(
        in link: VaultLink,
        relativePath: String,
        heading: String?,
        task: TaskItem
    ) throws -> String {
        let rendered = TaskRenderer.render(task)
        let (root, started) = try resolve(link: link)
        defer { endAccessing(url: root, started: started) }
        let url = root.appendingPathComponent(relativePath)

        // Read-modify-write under file coordination.
        let content = (try? coordinatedRead(at: url)) ?? ""
        var doc = MarkdownDocument(content: content)
        doc.prependTaskLine(rendered, underHeading: heading)
        try coordinatedWrite(doc.renderedContent(), to: url)
        return rendered
    }

    public func tasks(in link: VaultLink, relativePath: String, underHeading heading: String?) throws -> [LocatedTask] {
        let content = try readFile(in: link, relativePath: relativePath)
        return MarkdownDocument(content: content).tasks(underHeading: heading)
    }

    // MARK: - File coordination

    private func coordinatedRead(at url: URL) throws -> String {
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        var result: Result<String, Error> = .failure(VaultStoreError.readFailed(url.path))
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
            do {
                let data = try Data(contentsOf: readURL)
                result = .success(String(decoding: data, as: UTF8.self))
            } catch {
                result = .failure(VaultStoreError.readFailed(readURL.path))
            }
        }
        if let coordError { throw coordError }
        return try result.get()
    }

    private func coordinatedWrite(_ content: String, to url: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { writeURL in
            do {
                // Ensure parent directory exists for new files.
                let parent = writeURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
                try content.data(using: .utf8)?.write(to: writeURL, options: .atomic)
            } catch {
                writeError = VaultStoreError.writeFailed(writeURL.path)
            }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }
}
