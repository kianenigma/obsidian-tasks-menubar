import Foundation

/// Walks a vault folder and returns every task in every `.md` file, tagged with its location.
/// This is the whole-vault collection step a `tasks` query resolves against. It runs off the main
/// actor in the menu-bar app; cost is linear in the vault's markdown size.
public enum VaultScanner {
    public static func scan(root: URL) -> [IndexedTask] {
        let rootPath = root.standardizedFileURL.path
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: []
        ) else { return [] }

        var results: [IndexedTask] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name.hasPrefix(".") {
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard url.pathExtension.lowercased() == "md" else { continue }
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }

            let relative = relativePath(of: url, rootPath: rootPath)
            for entry in MarkdownDocument(content: content).indexedTasks() {
                results.append(IndexedTask(
                    task: entry.task,
                    path: relative,
                    heading: entry.heading,
                    lineNumber: entry.lineNumber,
                    line: entry.line
                ))
            }
        }
        return results
    }

    public static func markdownFiles(root: URL) -> [String] {
        let rootPath = root.standardizedFileURL.path
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else { return [] }

        var out: [String] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name.hasPrefix(".") {
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard url.pathExtension.lowercased() == "md" else { continue }
            out.append(relativePath(of: url, rootPath: rootPath))
        }
        return out.sorted()
    }

    private static func relativePath(of url: URL, rootPath: String) -> String {
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(rootPath + "/") else { return url.lastPathComponent }
        return String(full.dropFirst(rootPath.count + 1))
    }
}
