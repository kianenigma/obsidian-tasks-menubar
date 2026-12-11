import XCTest
@testable import VaultKit

/// Issue #51: the Tasks plugin's global query (Tasks → Settings → Global query) goes before every
/// query, unless the query says `ignore global query`.
final class GlobalQueryTests: XCTestCase {
    private func settings(globalQuery: String) throws -> TasksPluginSettings {
        let json = try JSONSerialization.data(withJSONObject: ["globalQuery": globalQuery])
        return try XCTUnwrap(TasksPluginSettings.parse(json))
    }

    private let tasks = [
        "- [ ] Call Sam #work",
        "- [x] Paid the bill #home",
        "- [ ] Water plants #home",
    ].enumerated().map { i, line in
        IndexedTask(task: TaskParser.parse(line: line)!, path: "Inbox.md", heading: nil, lineNumber: i, line: line)
    }

    private func descriptions(_ result: TasksPluginEngine.Result) -> [String] {
        result.groups.flatMap(\.tasks).map(\.task.description)
    }

    func testParsesTheGlobalQuery() throws {
        XCTAssertEqual(try settings(globalQuery: "not done\nlimit 5").globalQuery, "not done\nlimit 5")
        XCTAssertNil(try settings(globalQuery: "  \n").engineJSON, "a blank global query is none")
        XCTAssertEqual(TasksPluginSettings.defaults.globalQuery, "")
    }

    func testGlobalQueryAppliesToEveryBlock() throws {
        let vault = VaultIndex(tasks: tasks, tasksPluginSettings: try settings(globalQuery: "not done"))
        let engine = try TasksPluginEngine()
        let result = try engine.run(query: "path includes Inbox", queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertNil(result.error)
        XCTAssertEqual(descriptions(result), ["Call Sam", "Water plants"])
        let both = try engine.run(query: "tags include #home", queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertEqual(descriptions(both), ["Water plants"], "the global query and the block both filter")
    }

    func testIgnoreGlobalQueryOptsOut() throws {
        let vault = VaultIndex(tasks: tasks, tasksPluginSettings: try settings(globalQuery: "not done"))
        let result = try TasksPluginEngine().run(query: "ignore global query\npath includes Inbox", queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertNil(result.error)
        XCTAssertEqual(Set(descriptions(result)), ["Call Sam", "Paid the bill", "Water plants"])
    }

    func testWithoutAGlobalQueryNothingChanges() throws {
        let result = try TasksPluginEngine().run(query: "path includes Inbox", queryFilePath: "Dashboard.md", vault: VaultIndex(tasks: tasks))
        XCTAssertEqual(Set(descriptions(result)), ["Call Sam", "Paid the bill", "Water plants"])
    }

    func testQueryTabsUseTheGlobalQueryToo() throws {
        let vault = VaultIndex(tasks: tasks, tasksPluginSettings: try settings(globalQuery: "tags include #home"))
        let result = TaskListBuilder.build(query: "path includes Inbox", vault: vault, engine: try TasksPluginEngine())
        XCTAssertEqual(result.count, 2)
    }

    func testAnInvalidGlobalQueryShowsThePluginsError() throws {
        let vault = VaultIndex(tasks: tasks, tasksPluginSettings: try settings(globalQuery: "due on someday maybe"))
        let result = try TasksPluginEngine().run(query: "not done", queryFilePath: "Dashboard.md", vault: vault)
        XCTAssertNotNil(result.error)
    }
}
