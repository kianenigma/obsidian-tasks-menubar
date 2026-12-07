import Foundation
import JavaScriptCore

/// Runs `tasks` queries with the **Obsidian Tasks plugin's own query engine**, bundled from its
/// source (see `TasksEngine/`) into `Resources/tasks-engine.js` and executed in JavaScriptCore.
///
/// Swift still finds the task lines and query blocks; the plugin parses those lines and does all
/// filtering, sorting and grouping, so results match Obsidian.
///
/// Not thread-safe: use one instance per thread (the app uses it from the main actor).
public final class TasksPluginEngine {
    public struct Group: Equatable, Sendable {
        /// Display name: the group headings joined with " › " (empty when the query has no `group by`).
        public let name: String
        public let tasks: [IndexedTask]
    }

    public struct Result: Equatable, Sendable {
        public let groups: [Group]
        /// The plugin's error for an invalid query (shown instead of results), or nil.
        public let error: String?
        /// The plugin's `explain` text for the query.
        public let explanation: String
        public var taskCount: Int { groups.reduce(0) { $0 + $1.tasks.count } }
    }

    public enum EngineError: Error, CustomStringConvertible {
        case bundleMissing
        case javaScript(String)

        public var description: String {
            switch self {
            case .bundleMissing: return "tasks-engine.js is missing from the VaultKit bundle"
            case .javaScript(let message): return "Tasks engine error: \(message)"
            }
        }
    }

    /// Allow `filter/sort/group by function` in queries. Off by default, like the Tasks plugin,
    /// because those run JavaScript written inside notes.
    public var enableJavaScript = false

    private let context: JSContext
    private var lastException: String?
    /// Tasks last parsed by the engine; reloaded only when the vault's tasks change.
    private var loadedTasks: [IndexedTask]?
    private var byLocation: [String: IndexedTask] = [:]

    public init() throws {
        guard let url = Bundle.module.url(forResource: "tasks-engine", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            throw EngineError.bundleMissing
        }
        guard let context = JSContext() else { throw EngineError.javaScript("could not create a JSContext") }
        self.context = context
        context.name = "Tasks query engine"
        context.exceptionHandler = { [weak self] _, exception in
            self?.lastException = exception?.toString() ?? "unknown JavaScript exception"
        }
        Self.installConsole(in: context)

        context.evaluateScript(source, withSourceURL: url)
        try check()

        // `initialise` is async (it loads translations). JavaScriptCore runs pending promise jobs
        // before `evaluateScript` returns, so the flag is set by the time we read it.
        context.evaluateScript("""
            var __tasksEngineReady = false, __tasksEngineInitError = null;
            TasksEngine.initialise().then(
                function () { __tasksEngineReady = true; },
                function (e) { __tasksEngineInitError = String(e); });
            """)
        try check()
        if let error = context.objectForKeyedSubscript("__tasksEngineInitError"), !error.isNull {
            throw EngineError.javaScript(error.toString())
        }
        guard context.objectForKeyedSubscript("__tasksEngineReady")?.toBool() == true else {
            throw EngineError.javaScript("engine did not finish initialising")
        }
    }

    /// Runs one query block against every task in the vault.
    /// - Parameters:
    ///   - query: the text inside the ```` ```tasks ```` block.
    ///   - queryFilePath: vault-relative path of the note containing the block.
    ///   - allTasks: every task in the vault, with their original lines.
    public func run(query: String, queryFilePath: String, allTasks: [IndexedTask]) throws -> Result {
        if allTasks != loadedTasks {
            try load(allTasks)
        }
        let input: [String: Any] = [
            "query": query,
            "queryFilePath": queryFilePath,
            "enableJavaScript": enableJavaScript,
        ]
        let inputJSON = String(decoding: try JSONSerialization.data(withJSONObject: input), as: UTF8.self)

        let runQuery = context.objectForKeyedSubscript("TasksEngine")?.objectForKeyedSubscript("runQuery")
        let stringify = context.objectForKeyedSubscript("JSON")?.objectForKeyedSubscript("stringify")
        let parse = context.objectForKeyedSubscript("JSON")?.objectForKeyedSubscript("parse")
        guard let runQuery, let stringify, let parse else { throw EngineError.javaScript("TasksEngine.runQuery not found") }

        let output = runQuery.call(withArguments: [parse.call(withArguments: [inputJSON]) as Any])
        try check()
        guard let outputJSON = stringify.call(withArguments: [output as Any])?.toString() else {
            throw EngineError.javaScript("runQuery returned nothing")
        }
        try check()
        let decoded = try JSONDecoder().decode(Output.self, from: Data(outputJSON.utf8))

        let groups = decoded.groups.map { group in
            Group(
                name: group.names.map(Self.displayName).joined(separator: " › "),
                tasks: group.tasks.compactMap { byLocation["\($0.path)#\($0.lineNumber)"] }
            )
        }
        return Result(groups: groups, error: decoded.error, explanation: decoded.explanation)
    }

    // MARK: - Internals

    /// Hands every task line to the engine once; it parses them with the plugin's own parser.
    private func load(_ allTasks: [IndexedTask]) throws {
        let input: [String: Any] = [
            "tasks": allTasks.map { task -> [String: Any] in
                [
                    "path": task.path,
                    "lineNumber": task.lineNumber,
                    "line": task.line.isEmpty ? TaskRenderer.render(task.task) : task.line,
                    "heading": task.heading ?? NSNull(),
                ]
            },
        ]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: input), as: UTF8.self)
        guard let loadTasks = context.objectForKeyedSubscript("TasksEngine")?.objectForKeyedSubscript("loadTasks"),
              let parse = context.objectForKeyedSubscript("JSON")?.objectForKeyedSubscript("parse") else {
            throw EngineError.javaScript("TasksEngine.loadTasks not found")
        }
        loadTasks.call(withArguments: [parse.call(withArguments: [json]) as Any])
        try check()
        loadedTasks = allTasks
        byLocation = Dictionary(allTasks.map { ("\($0.path)#\($0.lineNumber)", $0) }, uniquingKeysWith: { first, _ in first })
    }

    private struct Output: Decodable {
        struct OutputGroup: Decodable {
            let names: [String]
            let tasks: [OutputTask]
        }
        struct OutputTask: Decodable {
            let path: String
            let lineNumber: Int
        }
        let error: String?
        let groups: [OutputGroup]
        let explanation: String
    }

    /// Group names are markdown that Obsidian renders: a hidden sort key like `%%2%%` is dropped,
    /// and wiki links (`[[Note]]`, `[[path|alias]]`) show as their link text. Do the same.
    static func displayName(_ raw: String) -> String {
        var name = raw
        if name.hasPrefix("%%"), let end = name.range(of: "%%", range: name.index(name.startIndex, offsetBy: 2)..<name.endIndex) {
            name = String(name[end.upperBound...])
        }
        let range = NSRange(name.startIndex..., in: name)
        name = aliasedLink.stringByReplacingMatches(in: name, range: range, withTemplate: "$1")
        return plainLink.stringByReplacingMatches(in: name, range: NSRange(name.startIndex..., in: name), withTemplate: "$1")
    }

    private static let aliasedLink = try! NSRegularExpression(pattern: #"\[\[[^\]|]+\|([^\]]+)\]\]"#)
    private static let plainLink = try! NSRegularExpression(pattern: #"\[\[([^\]|]+)\]\]"#)

    private func check() throws {
        if let message = lastException {
            lastException = nil
            throw EngineError.javaScript(message)
        }
    }

    private static func installConsole(in context: JSContext) {
        let log: @convention(block) (String) -> Void = { _ in }
        guard let console = JSValue(newObjectIn: context) else { return }
        for level in ["log", "info", "warn", "error", "debug"] {
            console.setObject(log, forKeyedSubscript: level as NSString)
        }
        context.setObject(console, forKeyedSubscript: "console" as NSString)
    }
}
