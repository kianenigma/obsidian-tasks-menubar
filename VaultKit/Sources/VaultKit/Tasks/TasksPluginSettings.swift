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

    /// The task with its status set from these settings.
    public func applied(to task: TaskItem) -> TaskItem {
        var task = task
        task.status = status(for: task.statusSymbol)
        return task
    }
}
