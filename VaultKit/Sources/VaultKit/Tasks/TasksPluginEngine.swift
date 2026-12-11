import Foundation
import JavaScriptCore

/// Runs `tasks` queries with the **Obsidian Tasks plugin's own query engine**, bundled from its
/// source (see `TasksEngine/`) into `Resources/tasks-engine.js` and executed in JavaScriptCore.
///
/// Swift still finds the task lines and query blocks; the plugin parses those lines and does all
/// filtering, sorting and grouping, so results match Obsidian.
///
/// Not thread-safe: use it from one thread at a time. The app goes through `TasksQueryRunner`,
/// an actor that keeps this work off the main thread.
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
    /// The vault last handed to the engine; reloaded only when it changes.
    private var loadedVault: VaultIndex?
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

    /// Freezes the engine's clock at `date`, so `today`, `next week` and other relative dates in
    /// queries resolve the same on every run (used for snapshot tests). `nil` restores the real
    /// clock. Only `new Date()` and `Date.now()` are pinned; dates built from values are unaffected.
    public func pinClock(to date: Date?) throws {
        let millis = date.map { String(Int64(($0.timeIntervalSince1970 * 1000).rounded())) } ?? "null"
        context.evaluateScript("""
            (function (fixed) {
                var Real = globalThis.__realDate || Date;
                globalThis.__realDate = Real;
                if (fixed === null) { globalThis.Date = Real; return; }
                function PinnedDate() {
                    if (!(this instanceof PinnedDate)) return new Real(fixed).toString();
                    return arguments.length === 0 ? new Real(fixed) : new Real(...arguments);
                }
                PinnedDate.prototype = Real.prototype;
                PinnedDate.now = function () { return fixed; };
                PinnedDate.UTC = Real.UTC;
                PinnedDate.parse = Real.parse;
                globalThis.Date = PinnedDate;
            })(\(millis));
            """)
        try check()
    }

    /// Runs one query block against the whole vault.
    /// - Parameters:
    ///   - query: the text inside the ```` ```tasks ```` block.
    ///   - queryFilePath: vault-relative path of the note containing the block.
    ///   - vault: every task (with its original line) and every note's frontmatter.
    public func run(query: String, queryFilePath: String, vault: VaultIndex) throws -> Result {
        if vault != loadedVault {
            try load(vault)
        }
        let input = QueryInput(query: query, queryFilePath: queryFilePath, enableJavaScript: enableJavaScript)
        let output = try call("runQuery", with: input)
        try check()
        guard let outputJSON = context.objectForKeyedSubscript("JSON")?
            .objectForKeyedSubscript("stringify")?
            .call(withArguments: [output as Any])?.toString() else {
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
        return Result(groups: groups, error: decoded.error.map { "Tasks query: \($0)" }, explanation: decoded.explanation)
    }

    /// Convenience for callers that only have tasks (no frontmatter).
    public func run(query: String, queryFilePath: String, allTasks: [IndexedTask]) throws -> Result {
        try run(query: query, queryFilePath: queryFilePath, vault: VaultIndex(tasks: allTasks))
    }

    // MARK: - Internals

    private struct QueryInput: Encodable {
        let query: String
        let queryFilePath: String
        let enableJavaScript: Bool
    }

    private struct LoadInput: Encodable {
        struct TaskLine: Encodable {
            let path: String
            let lineNumber: Int
            let line: String
            let heading: String?
        }
        struct File: Encodable {
            let path: String
            let frontmatter: [String: FrontmatterValue]?
            let tags: [String]
        }
        let tasks: [TaskLine]
        let files: [File]
        /// The vault's Tasks settings as JSON (`TasksPluginSettings.engineJSON`), or nil for defaults.
        let settingsJSON: String?
    }

    /// Hands every task line (and note frontmatter, and the vault's Tasks settings) to the engine
    /// once; the plugin parses them with its own parser and keeps them until the vault changes.
    private func load(_ vault: VaultIndex) throws {
        let input = LoadInput(
            tasks: vault.tasks.map {
                LoadInput.TaskLine(
                    path: $0.path,
                    lineNumber: $0.lineNumber,
                    line: $0.line.isEmpty ? TaskRenderer.render($0.task) : $0.line,
                    heading: $0.heading
                )
            },
            files: Set(vault.frontmatter.keys).union(vault.inlineTags.keys).sorted().map {
                LoadInput.File(path: $0, frontmatter: vault.frontmatter[$0], tags: vault.inlineTags[$0] ?? [])
            },
            settingsJSON: vault.tasksPluginSettings.engineJSON
        )
        _ = try call("loadTasks", with: input)
        try check()
        loadedVault = vault
        byLocation = Dictionary(vault.tasks.map { ("\($0.path)#\($0.lineNumber)", $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Calls `TasksEngine.<function>(JSON.parse(<input as JSON>))`.
    private func call<Input: Encodable>(_ function: String, with input: Input) throws -> JSValue? {
        let json = String(decoding: try JSONEncoder().encode(input), as: UTF8.self)
        guard let fn = context.objectForKeyedSubscript("TasksEngine")?.objectForKeyedSubscript(function),
              !fn.isUndefined,
              let parse = context.objectForKeyedSubscript("JSON")?.objectForKeyedSubscript("parse") else {
            throw EngineError.javaScript("TasksEngine.\(function) not found")
        }
        let argument = parse.call(withArguments: [json])
        try check()
        return fn.call(withArguments: [argument as Any])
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
