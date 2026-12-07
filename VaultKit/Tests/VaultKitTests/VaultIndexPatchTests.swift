import XCTest
@testable import VaultKit

/// `VaultScanner.apply(changes:to:root:)`: patching the index for changed notes must give the same
/// index as rescanning the whole vault.
final class VaultIndexPatchTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("VaultIndexPatchTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try write("Inbox.md", "# Inbox\n- [ ] Pay rent 📅 2026-01-05\n- [ ] Call mum #family\n")
        try write("Projects/Web.md", "---\ntags: [work]\n---\n## Backlog\n- [ ] Ship header ⏫\n")
        try write("Projects/Garden.md", "- [ ] Prune roses #home\n")
        try write("Notes.md", "No tasks, just a #idea tag.\n")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ path: String, _ content: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func move(_ from: String, _ to: String) throws {
        let target = root.appendingPathComponent(to)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: root.appendingPathComponent(from), to: target)
    }

    private func delete(_ path: String) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(path))
    }

    /// Applies `changes` to the index from before, and checks it matches a fresh scan.
    @discardableResult
    private func assertPatchMatchesRescan(
        from before: VaultIndex, changes: Set<String>, file: StaticString = #filePath, line: UInt = #line
    ) -> VaultIndex {
        let patched = VaultScanner.apply(changes: changes, to: before, root: root)
        let rescanned = VaultScanner.index(root: root)
        XCTAssertEqual(patched.files, rescanned.files, "files", file: file, line: line)
        XCTAssertEqual(patched.frontmatter, rescanned.frontmatter, "frontmatter", file: file, line: line)
        XCTAssertEqual(patched.inlineTags, rescanned.inlineTags, "inline tags", file: file, line: line)
        XCTAssertEqual(
            patched.tasks.sorted { $0.id < $1.id }, rescanned.tasks.sorted { $0.id < $1.id },
            "tasks", file: file, line: line
        )
        return patched
    }

    private func descriptions(_ index: VaultIndex, in path: String) -> [String] {
        index.tasks.filter { $0.path == path }.map(\.task.description)
    }

    func testAddedNote() throws {
        let before = VaultScanner.index(root: root)
        try write("Daily/2026-12-07.md", "---\ntags: daily\n---\n- [ ] Water plants #home\n")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Daily/2026-12-07.md"])
        XCTAssertEqual(descriptions(patched, in: "Daily/2026-12-07.md"), ["Water plants"])
    }

    func testChangedNoteKeepsItsPlaceInTaskOrder() throws {
        let before = VaultScanner.index(root: root)
        try write("Inbox.md", "# Inbox\n- [x] Pay rent 📅 2026-01-05 ✅ 2026-01-04\n- [ ] Call mum #family\n- [ ] New one\n")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Inbox.md"])
        XCTAssertEqual(descriptions(patched, in: "Inbox.md"), ["Pay rent", "Call mum", "New one"])
        XCTAssertTrue(patched.tasks.first { $0.task.description == "Pay rent" }!.task.isDone)

        // The other notes' tasks keep their relative order around the swapped-in ones.
        let others = { (index: VaultIndex) in index.tasks.filter { $0.path != "Inbox.md" }.map(\.id) }
        XCTAssertEqual(others(patched), others(before))
        let firstInbox = { (index: VaultIndex) in index.tasks.firstIndex { $0.path == "Inbox.md" } }
        XCTAssertEqual(firstInbox(patched), firstInbox(before))
    }

    func testChangedFrontmatterAndInlineTags() throws {
        let before = VaultScanner.index(root: root)
        try write("Projects/Web.md", "---\ntags: [work, urgent]\n---\n## Backlog\n- [ ] Ship header ⏫\nSee #design\n")
        try write("Notes.md", "No tags any more.\n")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Projects/Web.md", "Notes.md"])
        XCTAssertNil(patched.inlineTags["Notes.md"])
        XCTAssertEqual(patched.inlineTags["Projects/Web.md"], ["#design"])
    }

    func testRenamedNoteReportsBothPaths() throws {
        let before = VaultScanner.index(root: root)
        try move("Inbox.md", "Archive/Old Inbox.md")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Inbox.md", "Archive/Old Inbox.md"])
        XCTAssertFalse(patched.files.contains("Inbox.md"))
        XCTAssertEqual(descriptions(patched, in: "Archive/Old Inbox.md"), ["Pay rent", "Call mum"])
    }

    func testDeletedNote() throws {
        let before = VaultScanner.index(root: root)
        try delete("Projects/Garden.md")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Projects/Garden.md"])
        XCTAssertTrue(descriptions(patched, in: "Projects/Garden.md").isEmpty)
    }

    func testRenamedFolder() throws {
        let before = VaultScanner.index(root: root)
        try move("Projects", "Work")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Projects", "Work"])
        XCTAssertEqual(patched.files, ["Inbox.md", "Notes.md", "Work/Garden.md", "Work/Web.md"])
    }

    func testDeletedFolder() throws {
        let before = VaultScanner.index(root: root)
        try delete("Projects")
        let patched = assertPatchMatchesRescan(from: before, changes: ["Projects"])
        XCTAssertEqual(patched.files, ["Inbox.md", "Notes.md"])
    }

    func testHiddenAndNonMarkdownPathsAreIgnored() throws {
        let before = VaultScanner.index(root: root)
        try write(".obsidian/workspace.md", "- [ ] not a vault task\n")
        try write(".trash/Old.md", "- [ ] trashed\n")
        try write("Projects/image.png", "not markdown")
        let patched = VaultScanner.apply(
            changes: [".obsidian/workspace.md", ".trash/Old.md", "Projects/image.png", ".obsidian"],
            to: before, root: root
        )
        XCTAssertEqual(patched, before)
    }

    func testUnchangedNoteIsANoOpAndEmptyChangesReturnTheSameIndex() throws {
        let before = VaultScanner.index(root: root)
        XCTAssertEqual(VaultScanner.apply(changes: [], to: before, root: root), before)
        assertPatchMatchesRescan(from: before, changes: ["Inbox.md"])
    }

    func testIsHidden() {
        XCTAssertTrue(VaultScanner.isHidden(".obsidian/plugins/x.md"))
        XCTAssertTrue(VaultScanner.isHidden("Notes/.git/HEAD"))
        XCTAssertFalse(VaultScanner.isHidden("Notes/My.note.md"))
    }
}

/// `VaultWatcher` against a real temporary folder (FSEvents).
final class VaultWatcherTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("VaultWatcherTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testReportsChangedNotesInOneDebouncedBatch() throws {
        let batches = Batches()
        let delivered = expectation(description: "batch delivered")
        let watcher = VaultWatcher(root: root, debounce: 0.3) { change in
            batches.append(change)
            delivered.fulfill()
        }
        XCTAssertTrue(watcher.start())
        defer { watcher.stop() }
        Thread.sleep(forTimeInterval: 0.3)   // let the stream settle

        // A burst of saves, as Obsidian does while typing, plus files the vault scan never reads.
        for n in 0..<3 {
            try "- [ ] Task \(n)\n".write(to: root.appendingPathComponent("Inbox.md"), atomically: true, encoding: .utf8)
        }
        try "{}".write(to: root.appendingPathComponent(".obsidian/workspace.json"), atomically: true, encoding: .utf8)
        try "x".write(to: root.appendingPathComponent("image.png"), atomically: true, encoding: .utf8)

        wait(for: [delivered], timeout: 5)
        XCTAssertEqual(batches.all, [.paths(["Inbox.md"])])
    }
}

private final class Batches: @unchecked Sendable {
    private let lock = NSLock()
    private var changes: [VaultWatcher.Change] = []
    var all: [VaultWatcher.Change] { lock.withLock { changes } }
    func append(_ change: VaultWatcher.Change) { lock.withLock { changes.append(change) } }
}
