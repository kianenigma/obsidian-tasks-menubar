import CoreServices
import Foundation

/// Watches a vault folder with FSEvents and reports which notes changed, in batches.
///
/// Obsidian saves often while you type, so events are debounced: a batch is delivered once the
/// vault has been quiet for `debounce` seconds (or after `maxDelay`, so a long burst can't hold
/// updates back forever). Paths in a batch are vault-relative; hidden folders (`.obsidian`,
/// `.trash`, `.git`) and non-markdown files are left out, folders are kept (a renamed or deleted
/// folder is reported as one path). Feed a batch to `VaultScanner.apply(changes:to:root:)`.
public final class VaultWatcher {
    public enum Change: Equatable, Sendable {
        /// These vault-relative paths (notes or folders) changed.
        case paths(Set<String>)
        /// FSEvents dropped events or the vault folder itself moved: rescan the whole vault.
        case rescan
    }

    public let root: URL
    private let debounce: TimeInterval
    private let maxDelay: TimeInterval
    private let handler: @Sendable (Change) -> Void
    private let queue = DispatchQueue(label: "VaultWatcher")

    // Only touched on `queue`.
    private var stream: FSEventStreamRef?
    private var pending = Set<String>()
    private var needsRescan = false
    private var firstPendingAt: Date?
    private var flush: DispatchWorkItem?
    /// Real path of the root, which is what FSEvents reports (symlinks resolved, `/private/...`).
    private let resolvedRootPath: String

    /// - Parameter handler: called on a background queue with each batch.
    public init(
        root: URL,
        debounce: TimeInterval = 1,
        maxDelay: TimeInterval = 5,
        handler: @escaping @Sendable (Change) -> Void
    ) {
        self.root = root
        self.debounce = debounce
        self.maxDelay = maxDelay
        self.handler = handler
        resolvedRootPath = Self.realPath(root.path)
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }

    /// Starts watching. Returns false if FSEvents couldn't watch the folder.
    @discardableResult
    public func start() -> Bool {
        queue.sync {
            guard stream == nil else { return true }
            var context = FSEventStreamContext(
                version: 0,
                info: Unmanaged.passUnretained(self).toOpaque(),
                retain: nil, release: nil, copyDescription: nil
            )
            let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
                guard let info else { return }
                let watcher = Unmanaged<VaultWatcher>.fromOpaque(info).takeUnretainedValue()
                let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
                let flags = Array(UnsafeBufferPointer(start: flags, count: count))
                watcher.received(paths: paths, flags: flags)
            }
            let created = FSEventStreamCreate(
                nil, callback, &context,
                [root.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.2,
                FSEventStreamCreateFlags(
                    kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot
                )
            )
            guard let created else { return false }
            FSEventStreamSetDispatchQueue(created, queue)
            guard FSEventStreamStart(created) else {
                FSEventStreamInvalidate(created)
                FSEventStreamRelease(created)
                return false
            }
            stream = created
            return true
        }
    }

    public func stop() {
        queue.sync {
            flush?.cancel()
            flush = nil
            pending.removeAll()
            needsRescan = false
            firstPendingAt = nil
            guard let stream else { return }
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }

    // MARK: - Internals (on `queue`)

    private func received(paths: [String], flags: [FSEventStreamEventFlags]) {
        for (path, flag) in zip(paths, flags) {
            let flag = Int(flag)
            if flag & (kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged
                | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped) != 0 {
                needsRescan = true
                continue
            }
            guard let relative = relativePath(path), !relative.isEmpty else { continue }
            if relative == TasksPluginSettings.relativePath {
                // The Tasks settings changed (statuses, …): every task may read differently.
                needsRescan = true
                continue
            }
            guard !VaultScanner.isHidden(relative) else { continue }
            let isDirectory = flag & kFSEventStreamEventFlagItemIsDir != 0
            if isDirectory || VaultScanner.isMarkdown(relative) {
                pending.insert(relative)
            }
        }
        guard !pending.isEmpty || needsRescan else { return }
        let now = Date()
        if firstPendingAt == nil { firstPendingAt = now }
        flush?.cancel()
        let waited = now.timeIntervalSince(firstPendingAt ?? now)
        let delay = max(0, min(debounce, maxDelay - waited))
        let item = DispatchWorkItem { [weak self] in self?.deliver() }
        flush = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func deliver() {
        let change: Change = needsRescan ? .rescan : .paths(pending)
        pending.removeAll()
        needsRescan = false
        firstPendingAt = nil
        flush = nil
        handler(change)
    }

    private func relativePath(_ eventPath: String) -> String? {
        for rootPath in [resolvedRootPath, root.standardizedFileURL.path] {
            if eventPath == rootPath { return "" }
            if eventPath.hasPrefix(rootPath + "/") { return String(eventPath.dropFirst(rootPath.count + 1)) }
        }
        return nil
    }

    private static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
