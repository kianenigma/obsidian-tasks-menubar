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
        let result = TaskListBuilder.build(content: sample, filePath: "Notes.md", allTasks: [], onlyHeading: nil)

        XCTAssertEqual(result.count, 2, "completed tasks are not counted")
        XCTAssertEqual(describe(result.items), [
            "heading:Today:1",
            "task:Buy milk",
            "heading:Later:2",
            "task:Write report",
        ])
    }

    func testOnlyHeadingRestrictsToThatSection() {
        let result = TaskListBuilder.build(content: sample, filePath: "Notes.md", allTasks: [], onlyHeading: "Later")

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(describe(result.items), ["heading:Later:2", "task:Write report"])
    }

    private func describe(_ items: [TaskListItem]) -> [String] {
        items.map {
            switch $0 {
            case .heading(let text, let level): return "heading:\(text):\(level)"
            case .literalTask(let task, _): return "task:\(task.description)"
            case .group(let name, _): return "group:\(name)"
            case .emptyBlock: return "empty"
            case .unsupported(let lines): return "unsupported:\(lines.joined(separator: ","))"
            case .queryError(let message): return "error:\(message)"
            }
        }
    }
}
