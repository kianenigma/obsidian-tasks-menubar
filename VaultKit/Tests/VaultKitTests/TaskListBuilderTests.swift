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

    func testQueryBlocksWithoutAnEngineShowAnError() {
        let note = "```tasks\nnot done\n```"
        let result = TaskListBuilder.build(content: note, filePath: "D.md", vault: VaultIndex(), onlyHeading: nil, engine: nil, engineError: "boom")
        XCTAssertEqual(describe(result.items), ["error:The Tasks query engine failed to load: boom"])
    }

    private func describe(_ items: [TaskListItem]) -> [String] {
        items.map {
            switch $0 {
            case .heading(let text, let level): return "heading:\(text):\(level)"
            case .literalTask(let task, _): return "task:\(task.description)"
            case .group(let name, _): return "group:\(name)"
            case .emptyBlock: return "empty"
            case .queryError(let message): return "error:\(message)"
            }
        }
    }
}
