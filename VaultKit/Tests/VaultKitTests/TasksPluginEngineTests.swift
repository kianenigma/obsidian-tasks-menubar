import XCTest
@testable import VaultKit

/// Runs the bundled Tasks plugin query engine (JavaScriptCore) end to end.
final class TasksPluginEngineTests: XCTestCase {
    private static let engine = try! TasksPluginEngine()

    private func task(_ line: String, path: String = "Inbox.md", lineNumber: Int, heading: String? = nil) -> IndexedTask {
        IndexedTask(task: TaskParser.parse(line: line)!, path: path, heading: heading, lineNumber: lineNumber, line: line)
    }

    private lazy var tasks = [
        task("- [ ] Plumber ⏫ 📅 2026-01-05 #home", lineNumber: 1),
        task("- [ ] Later 📅 2099-01-01", lineNumber: 2),
        task("- [ ] Review 🔺 📅 2099-06-01", path: "Projects/Web.md", lineNumber: 4, heading: "This week"),
        task("- [x] Paid ✅ 2026-01-01", lineNumber: 3),
        task("- [-] Cancelled thing", lineNumber: 5),
    ]

    /// Issue #49: Swift finds a task line exactly when the plugin's own parser (`Task.fromLine`,
    /// what Obsidian runs) reads it as one, including numbered lists, blockquotes and callouts.
    func testSwiftFindsTheSameTaskLinesAsThePluginsParser() throws {
        let candidates = [
            "- [ ] dash", "* [ ] star", "+ [ ] plus", "1. [ ] numbered", "2) [x] numbered paren",
            "    10. [ ] nested numbered", "\t- [ ] tab", "> - [ ] quote", ">- [ ] tight quote",
            "> > - [/] nested quote", ">     - [ ] callout subtask", "> 1. [ ] quoted numbered",
            "-   [ ] spaces after marker",
            "1.[ ] no space", "a. [ ] letter", "-[ ] no space", "> plain quote", "> [!todo] Title",
            "1. plain item", "- plain bullet", "plain [ ] text", "- [] empty box",
        ]
        let indexed = candidates.enumerated().map { i, line in
            IndexedTask(task: TaskParser.parse(line: line) ?? TaskItem(description: line), path: "Lines.md", heading: nil, lineNumber: i, line: line)
        }
        let result = try Self.engine.run(query: "", queryFilePath: "Dashboard.md", allTasks: indexed)
        XCTAssertNil(result.error)
        let pluginReads = Set(result.groups.flatMap(\.tasks).map { candidates[$0.lineNumber] })
        let swiftReads = Set(candidates.filter { TaskParser.parse(line: $0) != nil })
        XCTAssertEqual(swiftReads, pluginReads)
        XCTAssertEqual(swiftReads.count, 13)
    }

    func testBooleanQueryAndGroupNames() throws {
        let result = try Self.engine.run(
            query: "not done\n(due before tomorrow) OR (priority is highest)\ngroup by priority",
            queryFilePath: "Dashboard.md",
            allTasks: tasks
        )
        XCTAssertNil(result.error)
        XCTAssertEqual(result.groups.map(\.name), ["Highest priority", "High priority"])
        XCTAssertEqual(result.groups.map { $0.tasks.map(\.lineNumber) }, [[4], [1]])
    }

    func testFilenameGroupsShowLinkText() throws {
        let result = try Self.engine.run(query: "not done\ngroup by filename", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertEqual(result.groups.map(\.name), ["Inbox", "Web"])
    }

    func testDoneIncludesCancelled() throws {
        let result = try Self.engine.run(query: "done", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertEqual(Set(result.groups.flatMap(\.tasks).map(\.lineNumber)), [3, 5])
    }

    func testInvalidQueryReturnsThePluginsError() throws {
        let result = try Self.engine.run(query: "not done\nthis is not a filter", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertNotNil(result.error)
        XCTAssertTrue(result.groups.isEmpty)
    }

    func testJavaScriptQueriesAreOffUnlessEnabled() throws {
        let engine = try TasksPluginEngine()
        let query = "group by function task.file.folder"
        XCTAssertNotNil(try engine.run(query: query, queryFilePath: "Dashboard.md", allTasks: tasks).error)
        engine.enableJavaScript = true
        let result = try engine.run(query: query, queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.groups.map(\.name), ["/", "Projects/"])
    }

    func testPinnedClockDrivesRelativeDates() throws {
        let engine = try TasksPluginEngine()
        var noon = DateComponents()
        (noon.year, noon.month, noon.day, noon.hour) = (2026, 1, 5, 12)
        try engine.pinClock(to: Calendar.current.date(from: noon))
        let today = try engine.run(query: "due today", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertEqual(today.groups.flatMap(\.tasks).map(\.lineNumber), [1])
        let before = try engine.run(query: "due before today", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertTrue(before.groups.flatMap(\.tasks).isEmpty)

        try engine.pinClock(to: nil)
        let real = try engine.run(query: "due before today", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertEqual(real.groups.flatMap(\.tasks).map(\.lineNumber), [1])
    }

    func testExplainText() throws {
        let result = try Self.engine.run(query: "due next week", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertTrue(result.explanation.contains("due date is between"), result.explanation)
    }

    func testDisplayName() {
        XCTAssertEqual(TasksPluginEngine.displayName("%%3%%Normal priority"), "Normal priority")
        XCTAssertEqual(TasksPluginEngine.displayName("[[Inbox]]"), "Inbox")
        XCTAssertEqual(TasksPluginEngine.displayName("[[Projects/Web|Web]] / x"), "Web / x")
    }

    func testFrontmatterReachesTheEngine() throws {
        let engine = try TasksPluginEngine()
        engine.enableJavaScript = true
        let vault = VaultIndex(
            tasks: tasks,
            files: ["Inbox.md", "Projects/Web.md"],
            frontmatter: ["Projects/Web.md": ["project": .string("web"), "tags": .list([.string("client")])]]
        )
        let byProperty = try engine.run(
            query: "filter by function task.file.property('project') === 'web'",
            queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertNil(byProperty.error)
        XCTAssertEqual(byProperty.groups.flatMap(\.tasks).map(\.path), ["Projects/Web.md"])

        let byTag = try engine.run(
            query: "filter by function task.file.tags.includes('#client')",
            queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertNil(byTag.error)
        XCTAssertEqual(byTag.groups.flatMap(\.tasks).map(\.path), ["Projects/Web.md"])
    }

    func testErrorsCarryTheTasksQueryPrefix() throws {
        let result = try Self.engine.run(query: "dew before tomorrow", queryFilePath: "Dashboard.md", allTasks: tasks)
        XCTAssertTrue(result.error?.hasPrefix("Tasks query: do not understand query") == true, result.error ?? "nil")
    }
}
