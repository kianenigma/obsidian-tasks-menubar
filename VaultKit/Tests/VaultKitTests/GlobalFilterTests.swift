import XCTest
@testable import VaultKit

/// Issue #48: with the Tasks plugin's global filter set, only checkbox lines containing it are
/// tasks, on the Swift side and in the bundled engine alike.
final class GlobalFilterTests: XCTestCase {
    private func settings(_ filter: String, remove: Bool = false) throws -> TasksPluginSettings {
        let json = try JSONSerialization.data(withJSONObject: ["globalFilter": filter, "removeGlobalFilter": remove])
        return try XCTUnwrap(TasksPluginSettings.parse(json))
    }

    private let lines = [
        "- [ ] Call Sam #task",
        "- [ ] Groceries list item",
        "- [x] Paid the bill #task ✅ 2026-12-10",
        "- [ ] Water plants #task #home",
        "- [ ] Mentions #tasks only",
        "- [ ] #task at the start",
    ]

    /// What Swift keeps: the scanner's rule, applied line by line.
    private func swiftTasks(_ settings: TasksPluginSettings) -> [IndexedTask] {
        lines.enumerated().compactMap { i, line in
            settings.task(TaskParser.parse(line: line)!, line: line).map {
                IndexedTask(task: $0, path: "Inbox.md", heading: nil, lineNumber: i, line: line)
            }
        }
    }

    func testParsesTheGlobalFilter() throws {
        let parsed = try settings("#task", remove: true)
        XCTAssertEqual(parsed.globalFilter, "#task")
        XCTAssertTrue(parsed.removeGlobalFilter)
        XCTAssertNil(try settings("").engineJSON, "an empty global filter is none")
    }

    /// The plugin's own parser (`Task.fromLine` with the filter set) keeps exactly the lines Swift
    /// keeps. Every line goes to the engine; it drops the ones without the filter itself.
    func testEngineAndSwiftKeepTheSameLines() throws {
        let filter = try settings("#task")
        let all = lines.enumerated().map { i, line in
            IndexedTask(task: TaskParser.parse(line: line)!, path: "Inbox.md", heading: nil, lineNumber: i, line: line)
        }
        let result = try TasksPluginEngine().run(query: "", queryFilePath: "Dashboard.md", vault: VaultIndex(tasks: all, tasksPluginSettings: filter))
        XCTAssertNil(result.error)
        XCTAssertEqual(Set(result.groups.flatMap(\.tasks).map(\.lineNumber)), Set(swiftTasks(filter).map(\.lineNumber)))
        XCTAssertEqual(swiftTasks(filter).map(\.task.description), ["Call Sam", "Paid the bill", "Water plants", "Mentions only", "at the start"],
                       "the plugin checks for the text, so `#tasks` counts: it contains `#task`")
    }

    func testTheFilterTagIsNotOneOfTheTasksTags() throws {
        let filter = try settings("#task")
        XCTAssertEqual(swiftTasks(filter).map(\.task.tags), [[], [], ["home"], ["tasks"], []], "only a tag equal to the filter goes")
        let engine = try TasksPluginEngine()
        let untagged = try engine.run(query: "no tags", queryFilePath: "Dashboard.md", vault: VaultIndex(tasks: swiftTasks(filter), tasksPluginSettings: filter))
        XCTAssertEqual(Set(untagged.groups.flatMap(\.tasks).map(\.task.description)), ["Call Sam", "Paid the bill", "at the start"],
                       "the plugin drops the filter tag too")
    }

    func testRemoveGlobalFilterFromDescription() throws {
        let line = "- [ ] TODO Call Sam"
        let task = TaskParser.parse(line: line)!
        XCTAssertEqual(try settings("TODO", remove: true).task(task, line: line)?.description, "Call Sam")
        XCTAssertEqual(try settings("TODO", remove: false).task(task, line: line)?.description, "TODO Call Sam")
        XCTAssertEqual(TasksPluginSettings.removeWord("TODO", from: "Call TODO Sam"), "Call Sam")
        XCTAssertEqual(TasksPluginSettings.removeWord("TODO", from: "TODOs stay"), "TODOs stay")
    }

    func testScannerAndNoteTabsSkipLinesWithoutTheFilter() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let settingsURL = root.appendingPathComponent(TasksPluginSettings.relativePath)
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try ##"{"globalFilter": "#task"}"##.write(to: settingsURL, atomically: true, encoding: .utf8)
        let note = "- [ ] Call Sam #task 📅 2026-01-01\n- [ ] Milk 📅 2026-01-01\n"
        try note.write(to: root.appendingPathComponent("Inbox.md"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let vault = VaultScanner.index(root: root)
        XCTAssertEqual(vault.tasks.map(\.task.description), ["Call Sam"])
        XCTAssertEqual(vault.overdueOrDueTodayTasks(now: Date()).count, 1)
        let tab = TaskListBuilder.build(content: note, filePath: "Inbox.md", vault: vault, onlyHeading: nil, engine: nil)
        XCTAssertEqual(tab.count, 1)
    }
}
