import XCTest
@testable import VaultKit

/// Issue #50: task statuses follow the Tasks plugin's status settings, on the Swift side and in
/// the bundled engine alike.
final class TasksPluginSettingsTests: XCTestCase {
    /// Shaped like the plugin's data.json: default core statuses, plus custom ones (as saved by
    /// Tasks → Settings → Statuses), one with a duplicate symbol and one with an unknown type.
    static let dataJSON = """
    {
      "globalFilter": "",
      "statusSettings": {
        "coreStatuses": [
          {"symbol": " ", "name": "Todo", "nextStatusSymbol": "x", "availableAsCommand": true, "type": "TODO"},
          {"symbol": "x", "name": "Done", "nextStatusSymbol": " ", "availableAsCommand": true, "type": "DONE"}
        ],
        "customStatuses": [
          {"symbol": "/", "name": "In Progress", "nextStatusSymbol": "x", "availableAsCommand": true, "type": "IN_PROGRESS"},
          {"symbol": "-", "name": "Cancelled", "nextStatusSymbol": " ", "availableAsCommand": true, "type": "CANCELLED"},
          {"symbol": "X", "name": "Done (capital)", "nextStatusSymbol": " ", "availableAsCommand": false, "type": "DONE"},
          {"symbol": ">", "name": "Forwarded", "nextStatusSymbol": "x", "availableAsCommand": false, "type": "NON_TASK"},
          {"symbol": "?", "name": "Waiting", "nextStatusSymbol": "x", "availableAsCommand": false, "type": "ON_HOLD"},
          {"symbol": "x", "name": "Duplicate x", "nextStatusSymbol": " ", "availableAsCommand": false, "type": "TODO"},
          {"symbol": "!", "name": "Odd type", "nextStatusSymbol": " ", "availableAsCommand": false, "type": "BOGUS"}
        ]
      }
    }
    """

    func testParsesStatusesLikeThePlugin() throws {
        let settings = try XCTUnwrap(TasksPluginSettings.parse(Data(Self.dataJSON.utf8)))
        XCTAssertEqual(settings.status(for: "X"), .done)
        XCTAssertEqual(settings.status(for: ">"), .nonTask)
        XCTAssertEqual(settings.status(for: "?"), .onHold)
        XCTAssertEqual(settings.status(for: "x"), .done, "the first status with a symbol wins")
        XCTAssertEqual(settings.status(for: "!"), .todo, "an unknown type reads as TODO")
        XCTAssertEqual(settings.status(for: "d"), .todo, "an unknown symbol is to do")
        XCTAssertNotNil(settings.engineJSON)
    }

    func testDefaultsWithoutSettings() throws {
        XCTAssertEqual(TasksPluginSettings.defaults.status(for: "X"), .todo)
        XCTAssertNil(TasksPluginSettings.defaults.engineJSON)
        XCTAssertNil(TasksPluginSettings.parse(Data("not json".utf8)))
        let noStatuses = try XCTUnwrap(TasksPluginSettings.parse(Data(#"{"globalQuery": ""}"#.utf8)))
        XCTAssertEqual(noStatuses, .defaults)
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertEqual(TasksPluginSettings.load(vaultRoot: empty), .defaults)
    }

    /// The scanner reads data.json from the vault and every task's status follows it, so the
    /// overdue count leaves out a custom done status.
    func testScannerAppliesTheVaultsStatusSettings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let settingsURL = root.appendingPathComponent(TasksPluginSettings.relativePath)
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.dataJSON.write(to: settingsURL, atomically: true, encoding: .utf8)
        try "- [X] Filed taxes 📅 2026-01-01\n- [>] Moved to next week 📅 2026-01-01\n- [ ] Call Sam 📅 2026-01-01\n"
            .write(to: root.appendingPathComponent("Inbox.md"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let vault = VaultScanner.index(root: root)
        XCTAssertEqual(vault.tasks.map(\.task.status), [.done, .nonTask, .todo])
        XCTAssertEqual(vault.overdueOrDueTodayTasks(now: Date()).map(\.task.description), ["Call Sam"])
    }

    /// The engine applies the same settings: `done` and `not done` split the tasks exactly as the
    /// Swift side's `isActionable` does, with and without the vault's settings.
    func testEngineAgreesWithSwiftOnWhatIsDone() throws {
        let symbols = [" ", "x", "X", "/", "-", ">", "?", "!", "d"]
        for settings in [TasksPluginSettings.defaults, try XCTUnwrap(TasksPluginSettings.parse(Data(Self.dataJSON.utf8)))] {
            let tasks = symbols.enumerated().map { i, symbol in
                let line = "- [\(symbol)] Task \(i)"
                return IndexedTask(task: settings.task(TaskParser.parse(line: line)!, line: line)!, path: "Inbox.md", heading: nil, lineNumber: i, line: line)
            }
            let engine = try TasksPluginEngine()
            let vault = VaultIndex(tasks: tasks, tasksPluginSettings: settings)
            let notDone = try engine.run(query: "not done", queryFilePath: "Dashboard.md", vault: vault)
            XCTAssertNil(notDone.error)
            XCTAssertEqual(
                Set(notDone.groups.flatMap(\.tasks).map(\.task.statusSymbol)),
                Set(tasks.filter(\.task.isActionable).map(\.task.statusSymbol)),
                "settings: \(settings.engineJSON == nil ? "defaults" : "custom")"
            )
            let done = try engine.run(query: "done", queryFilePath: "Dashboard.md", vault: vault)
            XCTAssertEqual(
                Set(done.groups.flatMap(\.tasks).map(\.task.statusSymbol)),
                Set(tasks.filter { !$0.task.isActionable }.map(\.task.statusSymbol))
            )
            let statusTypes = try engine.run(query: "group by status.type", queryFilePath: "Dashboard.md", vault: vault)
            for group in statusTypes.groups {
                for task in group.tasks {
                    XCTAssertTrue(group.name.contains(task.task.status.rawValue), "\(task.task.statusSymbol): plugin says \(group.name)")
                }
            }
        }
    }

    /// A note tab leaves out its own lines with a custom done status.
    func testNoteTabsHideCustomDoneStatuses() throws {
        let settings = try XCTUnwrap(TasksPluginSettings.parse(Data(Self.dataJSON.utf8)))
        let result = TaskListBuilder.build(
            content: "- [X] Filed\n- [?] Waiting on Sam\n- [ ] Open",
            filePath: "Inbox.md", vault: VaultIndex(tasksPluginSettings: settings),
            onlyHeading: nil, engine: nil
        )
        XCTAssertEqual(result.items.compactMap { item -> String? in
            if case .literalTask(let task) = item { return task.task.description } else { return nil }
        }, ["Waiting on Sam", "Open"])
    }
}
