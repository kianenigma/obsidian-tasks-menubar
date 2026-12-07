import XCTest
@testable import VaultKit

/// `VaultIndex.queryNotes` and `suggestedNotes(limit:)`: the notes the welcome guide offers as tabs.
final class NoteSuggestionsTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("NoteSuggestionsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try write("Dashboard.md", "# Dashboard\n```tasks\nnot done\ndue today\n```\n")
        try write("Inbox.md", "- [ ] Pay rent\n- [ ] Call mum\n- [x] Buy milk\n- [-] Cancelled\n")
        try write("Projects/Web.md", "- [ ] Ship header\n- [ ] Fix footer\n")
        try write("Garden.md", "- [ ] Prune roses\n- [x] Water\n")
        try write("Done.md", "- [x] All done\n")
        try write("Notes.md", "Just text.\n````md\n```tasks\nnot done\n```\n````\n")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ path: String, _ content: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    func testScanRecordsNotesWithTasksQueryBlocks() {
        let index = VaultScanner.index(root: root)
        XCTAssertEqual(index.queryNotes, ["Dashboard.md"], "a tasks block quoted inside another fence isn't a query")
    }

    func testDashboardsFirstThenMostOpenTasks() {
        let suggestions = VaultScanner.index(root: root).suggestedNotes()
        XCTAssertEqual(suggestions, [
            NoteSuggestion(path: "Dashboard.md", openTasks: 0, hasQueries: true),
            NoteSuggestion(path: "Inbox.md", openTasks: 2, hasQueries: false),
            NoteSuggestion(path: "Projects/Web.md", openTasks: 2, hasQueries: false),
            NoteSuggestion(path: "Garden.md", openTasks: 1, hasQueries: false),
        ], "done and cancelled tasks don't count; notes without open tasks or queries are left out")
    }

    func testLimit() {
        let suggestions = VaultScanner.index(root: root).suggestedNotes(limit: 2)
        XCTAssertEqual(suggestions.map(\.path), ["Dashboard.md", "Inbox.md"])
    }

    func testPatchingKeepsQueryNotesUpToDate() throws {
        let before = VaultScanner.index(root: root)
        try write("Inbox.md", "```tasks\ndone\n```\n")
        try FileManager.default.removeItem(at: root.appendingPathComponent("Dashboard.md"))
        let after = VaultScanner.apply(changes: ["Inbox.md", "Dashboard.md"], to: before, root: root)
        XCTAssertEqual(after.queryNotes, ["Inbox.md"])
        XCTAssertEqual(after, VaultScanner.index(root: root))
    }
}
