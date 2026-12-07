import XCTest
@testable import VaultKit

final class TaskListFilterTests: XCTestCase {
    private func task(_ line: String, in path: String = "Inbox.md", at lineNumber: Int = 0) -> IndexedTask {
        IndexedTask(task: TaskParser.parse(line: line)!, path: path, heading: nil, lineNumber: lineNumber, line: line)
    }

    private func describe(_ items: [TaskListItem]) -> [String] {
        items.map {
            switch $0 {
            case .heading(let text, _): return "# \(text)"
            case .literalTask(let task): return task.task.description
            case .group(let name, let tasks): return "[\(name)] " + tasks.map(\.task.description).joined(separator: ", ")
            case .emptyBlock: return "empty"
            case .queryError(let message): return "error: \(message)"
            case .headingNotFound(let heading, _): return "no heading \(heading)"
            }
        }
    }

    private lazy var items: [TaskListItem] = [
        .heading(text: "Home", level: 1),
        .heading(text: "Garden", level: 2),
        .literalTask(task("- [ ] Order tulip bulbs #garden", at: 1)),
        .heading(text: "Kitchen", level: 2),
        .literalTask(task("- [ ] Call the plumber about the leak #home", at: 3)),
        .heading(text: "Work", level: 1),
        .group(name: "Website Redesign.md", tasks: [
            task("- [ ] Ship the new header #work", in: "Projects/Website Redesign.md", at: 5),
            task("- [ ] Café menu copy", in: "Projects/Website Redesign.md", at: 6),
        ]),
        .emptyBlock,
        .queryError("Tasks query: do not understand"),
    ]

    func testBlankTextChangesNothing() {
        XCTAssertEqual(TaskListFilter.apply("  ", to: items), items)
    }

    func testKeepsMatchingTasksWithTheHeadingsAboveThem() {
        XCTAssertEqual(describe(TaskListFilter.apply("plumber", to: items)), [
            "# Home", "# Kitchen", "Call the plumber about the leak",
        ], "headings without a match, the empty block and the query error are dropped")
    }

    func testNarrowsGroupsAndDropsEmptyOnes() {
        XCTAssertEqual(describe(TaskListFilter.apply("header", to: items)), [
            "# Work", "[Website Redesign.md] Ship the new header",
        ])
    }

    func testMatchesTagsNoteNamesEveryWordAndIgnoresCaseAndAccents() {
        XCTAssertEqual(TaskListFilter.apply("#GARDEN", to: items).taskRows.map(\.lineNumber), [1])
        XCTAssertEqual(TaskListFilter.apply("redesign", to: items).taskRows.map(\.lineNumber), [5, 6])
        XCTAssertEqual(TaskListFilter.apply("cafe copy", to: items).taskRows.map(\.lineNumber), [6])
        XCTAssertEqual(TaskListFilter.apply("cafe header", to: items).taskRows.map(\.lineNumber), [])
    }

    func testTaskRowsListsEveryTaskInDisplayOrder() {
        XCTAssertEqual(items.taskRows.map(\.lineNumber), [1, 3, 5, 6])
    }
}
