import Foundation

/// The parts of the Obsidian Tasks plugin's settings that change what queries return, read from
/// the vault's `.obsidian/plugins/obsidian-tasks-plugin/data.json` (what the plugin saves).
/// Without that file, the plugin's defaults apply.
public struct TasksPluginSettings: Equatable, Sendable {
    /// Where the plugin keeps its settings, relative to the vault root.
    public static let relativePath = ".obsidian/plugins/obsidian-tasks-plugin/data.json"

    /// One status from the plugin's status settings (`StatusConfiguration`).
    public struct Status: Equatable, Sendable {
        public let symbol: String
        public let type: TaskItem.Status
    }

    /// The core statuses then the custom ones, in the plugin's order (`StatusSettings.allStatuses`).
    public var statuses: [Status]
    /// Tasks → Settings → Global query: put before every query, unless it says
    /// `ignore global query`. Empty when there is none.
    public var globalQuery = ""
    /// Tasks → Settings → Global filter: only checkbox lines containing this text are tasks.
    /// Empty when there is none.
    public var globalFilter = ""
    /// Tasks → Settings → Remove global filter from description: show tasks without it.
    public var removeGlobalFilter = false
    /// The settings JSON handed to the bundled engine, which applies it like the plugin does at
    /// load. Holds only the settings this app supports; nil means the plugin's defaults.
    public var engineJSON: String?

    /// The plugin's default statuses (`new StatusSettings()`): to do, done, in progress, cancelled.
    public static let defaults = TasksPluginSettings(
        statuses: [
            Status(symbol: " ", type: .todo), Status(symbol: "x", type: .done),
            Status(symbol: "/", type: .inProgress), Status(symbol: "-", type: .cancelled),
        ],
        engineJSON: nil
    )

    public init(statuses: [Status], engineJSON: String?) {
        self.statuses = statuses
        self.engineJSON = engineJSON
    }

    /// What a checkbox symbol means, like the plugin's `StatusRegistry.bySymbolOrCreate`: the first
    /// status registered with that symbol, else an unknown status of type TODO (so `[X]` is to do
    /// unless a status says otherwise).
    public func status(for symbol: String) -> TaskItem.Status {
        statuses.first { $0.symbol == symbol }?.type ?? .todo
    }

    /// Reads the vault's Tasks settings; the defaults when the file is missing or unreadable.
    public static func load(vaultRoot: URL) -> TasksPluginSettings {
        guard let data = try? Data(contentsOf: vaultRoot.appendingPathComponent(relativePath)) else { return .defaults }
        return parse(data) ?? .defaults
    }

    /// Parses `data.json`. Nil when it isn't a JSON object.
    public static func parse(_ data: Data) -> TasksPluginSettings? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var settings = TasksPluginSettings.defaults
        var forEngine: [String: Any] = [:]

        if let statusSettings = root["statusSettings"] as? [String: Any] {
            let core = statuses(in: statusSettings["coreStatuses"])
            let custom = statuses(in: statusSettings["customStatuses"])
            if let core, let custom {
                settings.statuses = core + custom
                forEngine["statusSettings"] = statusSettings
            }
        }

        if let globalQuery = root["globalQuery"] as? String, !globalQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            settings.globalQuery = globalQuery
            forEngine["globalQuery"] = globalQuery
        }

        if let globalFilter = root["globalFilter"] as? String, !globalFilter.isEmpty {
            settings.globalFilter = globalFilter
            settings.removeGlobalFilter = root["removeGlobalFilter"] as? Bool ?? false
            forEngine["globalFilter"] = globalFilter
            forEngine["removeGlobalFilter"] = settings.removeGlobalFilter
        }

        if !forEngine.isEmpty,
           let json = try? JSONSerialization.data(withJSONObject: forEngine, options: [.sortedKeys]) {
            settings.engineJSON = String(decoding: json, as: UTF8.self)
        }
        return settings
    }

    /// The statuses in one of `statusSettings`' lists, like the plugin reads them: a missing
    /// symbol is `" "` and an unknown type is TODO (`getSettings`).
    private static func statuses(in value: Any?) -> [Status]? {
        guard let list = value as? [[String: Any]] else { return nil }
        return list.map { entry in
            let symbol = entry["symbol"] as? String ?? " "
            let type = (entry["type"] as? String).flatMap(TaskItem.Status.init(rawValue:)) ?? .todo
            return Status(symbol: symbol, type: type)
        }
    }

    /// The task as the plugin reads it under these settings (`Task.fromLine`), or nil when the
    /// line isn't a task for the plugin because it lacks the global filter. Sets the status, drops
    /// a tag equal to the global filter, and removes the filter word from the description when
    /// *Remove global filter from description* is on (as the plugin does when showing a task).
    /// - Parameter line: the task's markdown line; `task` is what `TaskParser` made of it.
    public func task(_ task: TaskItem, line: String) -> TaskItem? {
        var task = task
        if !globalFilter.isEmpty {
            guard let body = TaskParser.body(of: line), body.contains(globalFilter) else { return nil }
            task.tags.removeAll { "#" + $0 == globalFilter }
            if removeGlobalFilter { task.description = Self.removeWord(globalFilter, from: task.description) }
        }
        task.status = status(for: task.statusSymbol)
        return task
    }

    /// The plugin's `GlobalFilter.removeAsWordFrom`: drops `word` where it stands alone.
    static func removeWord(_ word: String, from description: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: word)
        guard let regex = try? NSRegularExpression(pattern: "(^|\\s)" + escaped + "($|\\s)") else { return description }
        let range = NSRange(description.startIndex..., in: description)
        guard regex.firstMatch(in: description, range: range) != nil else { return description }
        var result = regex.stringByReplacingMatches(in: description, range: range, withTemplate: "$1$2")
        if let doubleSpace = result.range(of: "  ") { result.replaceSubrange(doubleSpace, with: " ") }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
