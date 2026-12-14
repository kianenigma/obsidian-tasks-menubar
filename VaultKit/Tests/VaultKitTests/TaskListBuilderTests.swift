import XCTest
@testable import VaultKit

final class TaskListBuilderTests: XCTestCase {
    private let sample = """
    # Today
    - [ ] Buy milk
    - [x] Already done
    ## Later
    - [ ] Write report
    """

    func testEmitsHeadingsAndActionableLiteralTasksInOrder() {
        let result = TaskListBuilder.build(content: sample, filePath: "Notes.md", vault: VaultIndex(), onlyHeading: nil, engine: nil)

        XCTAssertEqual(result.count, 2, "completed tasks are not counted")
        XCTAssertEqual(describe(result.items), [
            "heading:Today:1",
            "task:Buy milk",
            "heading:Later:2",
            "task:Write report",
        ])
    }

    func testOnlyHeadingRestrictsToThatSection() {
        let result = TaskListBuilder.build(content: sample, filePath: "Notes.md", vault: VaultIndex(), onlyHeading: "Later", engine: nil)

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(describe(result.items), ["heading:Later:2", "task:Write report"])
    }

    func testAHeadingTheNoteDoesNotHaveIsReported() {
        let result = TaskListBuilder.build(content: sample, filePath: "Notes.md", vault: VaultIndex(), onlyHeading: "Someday", engine: nil)

        XCTAssertEqual(result.count, 0)
        XCTAssertEqual(describe(result.items), ["no-heading:Notes.md#Someday"])
    }

    func testAHeadingWithNoOpenTasksIsEmptyNotMissing() {
        let note = "# Today\n- [x] Done already\n# Later\n- [ ] Write report"
        let result = TaskListBuilder.build(content: note, filePath: "Notes.md", vault: VaultIndex(), onlyHeading: "Today", engine: nil)

        XCTAssertEqual(result.items, [])
    }

    func testLiteralTasksKeepTheirNestingLevelAndLocation() {
        let note = """
        # Trip
        - [ ] Pack
            - [ ] Clothes
            \t- [ ] Socks
            - [ ] Charger
        - [ ] Book hotel
        """
        let result = TaskListBuilder.build(content: note, filePath: "Trip.md", vault: VaultIndex(), onlyHeading: nil, engine: nil)

        XCTAssertEqual(describe(result.items), [
            "heading:Trip:1",
            "task:Pack",
            "task:  Clothes",
            "task:    Socks",
            "task:  Charger",
            "task:Book hotel",
        ])
        guard case .literalTask(let socks) = result.items[3] else { return XCTFail("not a task") }
        XCTAssertEqual(socks.path, "Trip.md")
        XCTAssertEqual(socks.lineNumber, 3)
        XCTAssertEqual(socks.line, "    \t- [ ] Socks")
    }

    func testQueryBlocksResolveThroughThePluginAndCountTasksOnce() throws {
        let note = """
        # Dashboard
        ```tasks
        not done
        tag includes #work
        ```
        ```tasks
        not done
        (priority is highest) OR (description includes Ship)
        group by filename
        ```
        ```tasks
        done
        path includes Nowhere
        ```
        """
        let lines = [
            "- [ ] Review designs 🔺 #work",
            "- [ ] Ship header #work",
            "- [ ] Water plants #home",
            "- [x] Paid bill",
        ]
        let tasks = lines.enumerated().map { i, line in
            IndexedTask(task: TaskParser.parse(line: line)!, path: "Projects/Web.md", heading: nil, lineNumber: i, line: line)
        }
        let result = TaskListBuilder.build(
            content: note, filePath: "Dashboard.md", vault: VaultIndex(tasks: tasks),
            onlyHeading: nil, engine: try TasksPluginEngine()
        )
        XCTAssertEqual(describe(result.items), [
            "heading:Dashboard:1",
            "group:",
            "group:Web",
            "empty",
        ])
        XCTAssertEqual(result.count, 2, "both blocks show the same two tasks; each counts once")
    }

    /// Issue #45: a query without `not done` lists done subtasks as well; they keep their done
    /// status, so the panel can draw them checked rather than as open tasks.
    func testQueryResultsKeepDoneAndCancelledStatusOfNestedTasks() throws {
        let foo = """
        - [ ] Parent ⏫
            - [x] Done child ⏫ ✅ 2026-12-01
            - [ ] Open child 🔼
                - [x] Done grandchild 🔽
        - Plain bullet
            - [x] Done under a bullet ⏫
        - [-] Cancelled 🔼
        """
        let tasks = MarkdownDocument(content: foo).indexedTasks().map {
            IndexedTask(task: $0.task, path: "Foo.md", heading: $0.heading, lineNumber: $0.lineNumber, line: $0.line, nestingLevel: $0.nestingLevel)
        }
        let dashboard = "```tasks\npath includes Foo\npriority is not none\ngroup by priority\n```"
        let result = TaskListBuilder.build(
            content: dashboard, filePath: "Dashboard.md", vault: VaultIndex(tasks: tasks),
            onlyHeading: nil, engine: try TasksPluginEngine()
        )
        let shown = result.items.flatMap { item -> [String] in
            guard case .group(_, let tasks) = item else { return [] }
            return tasks.map { "\($0.task.description): \($0.task.status)" }
        }
        XCTAssertEqual(Set(shown), [
            "Parent: todo", "Done child: done", "Open child: todo", "Done grandchild: done",
            "Done under a bullet: done", "Cancelled: cancelled",
        ])
    }

    /// Issue #47: a `tasks` block in a callout runs like any other.
    func testQueryBlocksInCalloutsRun() throws {
        let note = """
        > [!todo] High priority
        > ```tasks
        > not done
        > priority is high
        > ```
        """
        let lines = ["- [ ] Ship it ⏫", "- [ ] Later 🔽"]
        let tasks = lines.enumerated().map { i, line in
            IndexedTask(task: TaskParser.parse(line: line)!, path: "Work.md", heading: nil, lineNumber: i, line: line)
        }
        let result = TaskListBuilder.build(
            content: note, filePath: "Dashboard.md", vault: VaultIndex(tasks: tasks),
            onlyHeading: nil, engine: try TasksPluginEngine()
        )
        XCTAssertEqual(describe(result.items), ["group:"])
        XCTAssertEqual(result.count, 1)
    }

    func testQueryBlocksWithoutAnEngineShowAnError() {
        let note = "```tasks\nnot done\n```"
        let result = TaskListBuilder.build(content: note, filePath: "D.md", vault: VaultIndex(), onlyHeading: nil, engine: nil, engineError: "boom")
        XCTAssertEqual(describe(result.items), ["error:The Tasks query engine failed to load: boom"])
    }

    private func describe(_ items: [TaskListItem]) -> [String] {
        items.map {
            switch $0 {
            case .heading(let text, let level): return "heading:\(text):\(level)"
            case .literalTask(let task): return "task:\(String(repeating: "  ", count: task.nestingLevel))\(task.task.description)"
            case .group(let name, _): return "group:\(name)"
            case .emptyBlock: return "empty"
            case .queryError(let message): return "error:\(message)"
            case .headingNotFound(let heading, let file): return "no-heading:\(file)#\(heading)"
            }
        }
    }
}

/// Query tabs: a Tasks query run against the whole vault, without a note.
final class QueryTabTests: XCTestCase {
    private static let engine = try! TasksPluginEngine()

    /// A date `days` from today, as the Tasks plugin writes it.
    private func day(_ days: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: days, to: Date())!
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func vault(_ lines: [(String, String)]) -> VaultIndex {
        var index = VaultIndex()
        for (n, (path, line)) in lines.enumerated() {
            index.tasks.append(IndexedTask(task: TaskParser.parse(line: line)!, path: path, heading: nil, lineNumber: n, line: line))
        }
        index.files = Array(Set(lines.map(\.0))).sorted()
        return index
    }

    private lazy var sample = vault([
        ("Inbox.md", "- [ ] Pay rent 📅 \(day(0))"),
        ("Inbox.md", "- [ ] Urgent call 🔺 📅 \(day(0))"),
        ("Inbox.md", "- [x] Done today 📅 \(day(0)) ✅ \(day(0))"),
        ("Work.md", "- [ ] Late report 📅 \(day(-3))"),
        ("Work.md", "- [ ] Later report 📅 \(day(-1))"),
        ("Work.md", "- [ ] Tomorrow thing 📅 \(day(1))"),
        ("Work.md", "- [ ] In a week 📅 \(day(7))"),
        ("Work.md", "- [ ] Too far 📅 \(day(8))"),
        ("Home.md", "- [ ] No date"),
    ])

    private func run(_ name: String) -> [String] {
        let query = Preset.starterTabs().first { $0.name == name }!.query
        let result = TaskListBuilder.build(query: query, vault: sample, engine: Self.engine)
        return result.items.flatMap { item -> [String] in
            guard case .group(let group, let tasks) = item else { return ["\(item)"] }
            return (group.isEmpty ? [] : ["[\(group)]"]) + tasks.map(\.task.description)
        }
    }

    func testTodayStarterTab() {
        XCTAssertEqual(run("Today"), ["Urgent call", "Pay rent"], "sorted by priority, done tasks hidden")
    }

    func testOverdueStarterTab() {
        XCTAssertEqual(run("Overdue"), ["Late report", "Later report"])
    }

    func testNextSevenDaysStarterTab() {
        let rows = run("Next 7 days")
        XCTAssertEqual(rows.filter { !$0.hasPrefix("[") }, ["Tomorrow thing", "In a week"])
        XCTAssertEqual(rows.filter { $0.hasPrefix("[") }.count, 2, "grouped by due date: \(rows)")
    }

    func testCountsDistinctTasks() {
        let result = TaskListBuilder.build(query: "not done", vault: sample, engine: Self.engine)
        XCTAssertEqual(result.count, 8)
    }

    func testInvalidQueryShowsThePluginsError() {
        let result = TaskListBuilder.build(query: "not done\ndew before tomorrow", vault: sample, engine: Self.engine)
        guard case .queryError(let message) = result.items.first else {
            return XCTFail("expected an error, got \(result.items)")
        }
        XCTAssertTrue(message.contains("dew before tomorrow"), message)
        XCTAssertEqual(result.count, 0)
    }

    func testNoMatchesIsAnEmptyBlock() {
        let result = TaskListBuilder.build(query: "path includes Nowhere", vault: sample, engine: Self.engine)
        XCTAssertEqual(result.items, [.emptyBlock])
    }

    func testMissingEngineIsReported() {
        let result = TaskListBuilder.build(query: "not done", vault: sample, engine: nil, engineError: "boom")
        XCTAssertEqual(result.items, [.queryError("The Tasks query engine failed to load: boom")])
    }

    func testRunnerBuildsAndChecksQueryTabs() async {
        let runner = TasksQueryRunner()
        let tab = Preset(name: "Overdue", query: "not done\ndue before today")
        let rows = await runner.build(preset: tab, noteContent: nil, vault: sample, allowJavaScript: false)
        XCTAssertEqual(rows.count, 2)

        let valid = await runner.check(query: "not done\ndue before today", vault: sample, allowJavaScript: false)
        guard case .valid(let count, let explanation) = valid else { return XCTFail("\(valid)") }
        XCTAssertEqual(count, 2)
        XCTAssertFalse(explanation.isEmpty)

        let invalid = await runner.check(query: "dew before tomorrow", vault: sample, allowJavaScript: false)
        guard case .invalid(let message) = invalid else { return XCTFail("\(invalid)") }
        XCTAssertTrue(message.contains("do not understand"), message)
    }
}
