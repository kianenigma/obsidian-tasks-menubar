import XCTest
@testable import VaultKit

final class TasksQueryTests: XCTestCase {
    private func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)!
    }

    private func makeTask(
        _ description: String,
        path: String,
        done: Bool = false,
        priority: TaskPriority? = nil,
        due: String? = nil,
        tags: [String] = [],
        heading: String? = nil,
        line: Int = 0
    ) -> IndexedTask {
        IndexedTask(
            task: TaskItem(description: description, isDone: done, priority: priority, dueDate: due.map(date), tags: tags),
            path: path,
            heading: heading,
            lineNumber: line
        )
    }

    private lazy var corpus: [IndexedTask] = [
        makeTask("Valentyna vault recovery", path: "🐮 RTM/🚨 ASAP.md", priority: .highest, line: 5),
        makeTask("Elsa operation", path: "🐮 RTM/🚨 ASAP.md", priority: .highest, line: 6),
        makeTask("Macbook speed", path: "🐮 RTM/🚨 ASAP.md", line: 7),
        makeTask("Already done", path: "🐮 RTM/🚨 ASAP.md", done: true, line: 24),
        makeTask("Standup", path: "🐮 RTM/🗓️ Daily/2026-07-06.md", priority: .high, due: "2026-07-06", line: 3),
        makeTask("Groceries", path: "🐮 RTM/🤑 shopping-selling.md", priority: .medium, due: "2026-07-05", line: 2),
        makeTask("Annual review", path: "🐮 RTM/🎍 annual/2026.md", priority: .high, line: 4),
        makeTask("No priority task", path: "🐮 RTM/💡 ideas.md", line: 1),
        makeTask("Unrelated note task", path: "Clippings/Article.md", priority: .low, line: 9)
    ]

    func testPathIncludesAndNotDone() {
        let query = TasksQuery.parse("path includes ASAP\nnot done")
        let groups = query.apply(to: corpus)
        XCTAssertEqual(groups.count, 1)
        let descriptions = groups[0].tasks.map(\.task.description)
        XCTAssertEqual(Set(descriptions), ["Valentyna vault recovery", "Elsa operation", "Macbook speed"])
        XCTAssertFalse(descriptions.contains("Already done"))
    }

    func testCancelledCountsAsDoneLikeTheTasksPlugin() {
        func task(_ d: String, _ symbol: String) -> IndexedTask {
            IndexedTask(task: TaskItem(description: d, isDone: symbol.lowercased() == "x", statusSymbol: symbol),
                        path: "Inbox.md", heading: nil, lineNumber: 0)
        }
        let tasks = [task("todo", " "), task("in progress", "/"), task("cancelled", "-"), task("done", "x"), task("custom", "?")]

        let notDone = TasksQuery.parse("not done").apply(to: tasks).flatMap(\.tasks).map(\.task.description)
        XCTAssertEqual(Set(notDone), ["todo", "in progress", "custom"])

        let done = TasksQuery.parse("done").apply(to: tasks).flatMap(\.tasks).map(\.task.description)
        XCTAssertEqual(Set(done), ["cancelled", "done"])
    }

    func testGroupByPathAndFilenameDropMarkdownExtension() {
        let byFile = TasksQuery.parse("path includes ASAP\ngroup by filename").apply(to: corpus)
        XCTAssertEqual(byFile.map(\.name), ["🚨 ASAP"])
        let byPath = TasksQuery.parse("path includes ASAP\ngroup by path").apply(to: corpus)
        XCTAssertEqual(byPath.map(\.name), ["🐮 RTM/🚨 ASAP"])
    }

    func testStartsFilterKeepsTasksWithoutStartDate() {
        let withStart = IndexedTask(task: TaskItem(description: "late start", startDate: date("2026-12-20")), path: "a.md", heading: nil, lineNumber: 0)
        let early = IndexedTask(task: TaskItem(description: "early start", startDate: date("2026-12-01")), path: "a.md", heading: nil, lineNumber: 1)
        let none = IndexedTask(task: TaskItem(description: "no start"), path: "a.md", heading: nil, lineNumber: 2)
        let names = TasksQuery.parse("starts before 2026-12-15").apply(to: [withStart, early, none]).flatMap(\.tasks).map(\.task.description)
        XCTAssertEqual(Set(names), ["early start", "no start"])
    }

    func testGroupLabelsMatchTheTasksPlugin() {
        let cancelled = IndexedTask(task: TaskItem(description: "c", statusSymbol: "-"), path: "Projects/a.md", heading: nil, lineNumber: 0)
        let inProgress = IndexedTask(task: TaskItem(description: "p", statusSymbol: "/"), path: "Projects/a.md", heading: nil, lineNumber: 1)
        let done = IndexedTask(task: TaskItem(description: "d", isDone: true), path: "b.md", heading: nil, lineNumber: 0)
        let tasks = [cancelled, inProgress, done]
        XCTAssertEqual(TasksQuery.parse("group by status").apply(to: tasks).map(\.name), ["Done", "Todo"])
        XCTAssertEqual(TasksQuery.parse("group by folder").apply(to: tasks).map(\.name), ["/", "Projects/"])
        XCTAssertEqual(TasksQuery.parse("group by priority").apply(to: tasks).map(\.name), ["Normal priority"])
    }

    func testHasDueDateGroupedByDue() {
        let query = TasksQuery.parse("path includes 🐮\nnot done\nhas due date\ngroup by due")
        let groups = query.apply(to: corpus)
        XCTAssertEqual(groups.map(\.name), ["2026-07-05 Sunday", "2026-07-06 Monday"])
        XCTAssertEqual(groups[0].tasks.first?.task.description, "Groceries")
    }

    func testNoDueDateWithPriorityGroupedByPriority() {
        let query = TasksQuery.parse("""
        path includes 🐮
        path does not include shopping
        path does not include annual
        not done
        no due date
        priority is not none
        group by priority
        """)
        let groups = query.apply(to: corpus)
        XCTAssertEqual(groups.map(\.name), ["Highest priority"])
        XCTAssertEqual(Set(groups[0].tasks.map(\.task.description)), ["Valentyna vault recovery", "Elsa operation"])
    }

    func testGroupByFunctionFilePath() {
        let query = TasksQuery.parse("path includes ASAP\nnot done\ngroup by function task.file.path")
        let groups = query.apply(to: corpus)
        XCTAssertEqual(groups.map(\.name), ["🐮 RTM/🚨 ASAP.md"])
        XCTAssertTrue(query.unsupportedLines.isEmpty)
    }

    func testSortByFunctionWeekdayIsRecognized() {
        let query = TasksQuery.parse("not done\nhas due date\nsort by function task.due.format(\"dddd\")")
        XCTAssertTrue(query.unsupportedLines.isEmpty)
        let groups = query.apply(to: corpus)
        XCTAssertEqual(groups[0].tasks.count, 2)
    }

    func testPriorityAboveAndBelow() {
        let above = TasksQuery.parse("priority is above medium").apply(to: corpus)[0].tasks
        XCTAssertTrue(above.allSatisfy { ($0.task.priority == .high) || ($0.task.priority == .highest) })

        let below = TasksQuery.parse("priority is below medium").apply(to: corpus)[0].tasks
        XCTAssertFalse(below.contains { $0.task.priority == .medium || $0.task.priority == .high || $0.task.priority == .highest })
        XCTAssertTrue(below.contains { $0.task.priority == nil })
    }

    func testDateComparisonBeforeAbsolute() {
        let query = TasksQuery.parse("due before 2026-07-06")
        let tasks = query.apply(to: corpus)[0].tasks
        XCTAssertEqual(tasks.map(\.task.description), ["Groceries"])
    }

    func testLimit() {
        let query = TasksQuery.parse("path includes 🐮\nnot done\nlimit 2")
        XCTAssertEqual(query.apply(to: corpus)[0].tasks.count, 2)
    }

    func testUnsupportedLinesSurfaced() {
        let query = TasksQuery.parse("not done\nfilter by function task.description.length > 3\n(due today) OR (priority is high)")
        XCTAssertEqual(query.unsupportedLines.count, 2)
    }

    func testPresentationLinesIgnored() {
        let query = TasksQuery.parse("not done\nhide edit button\nshort mode\nshow urgency")
        XCTAssertTrue(query.unsupportedLines.isEmpty)
    }
}

final class MarkdownQueryBlockTests: XCTestCase {
    func testExtractsTasksBlocksWithHeadingsIgnoringOtherFences() {
        let doc = MarkdownDocument(content: """
        # Dashboard

        ```button
        name Do thing
        ```

        ## ASAP Not Done
        ```tasks
        path includes ASAP
        not done
        ```

        ## With Due
        ```tasks
        has due date
        group by due
        ```
        """)
        let blocks = doc.taskQueryBlocks()
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[0].heading, "ASAP Not Done")
        XCTAssertTrue(blocks[0].query.contains("path includes ASAP"))
        XCTAssertEqual(blocks[1].heading, "With Due")
    }

    func testIndexedTasksTracksHeadingAndSkipsFencedTasks() {
        let doc = MarkdownDocument(content: """
        # Top

        - [ ] Loose task

        ## Section
        - [ ] Section task 🔺
        ```tasks
        not done
        ```
        - [x] Done in section
        """)
        let indexed = doc.indexedTasks()
        XCTAssertEqual(indexed.count, 3)
        XCTAssertEqual(indexed[0].heading, "Top")
        XCTAssertEqual(indexed[1].heading, "Section")
        XCTAssertEqual(indexed[1].task.priority, .highest)
        XCTAssertTrue(indexed[2].task.isDone)
    }
}
