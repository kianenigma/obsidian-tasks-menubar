import Foundation

public enum TaskPriority: String, Codable, CaseIterable, Sendable {
    case highest, high, medium, low, lowest

    public var emoji: String {
        switch self {
        case .highest: return "🔺"
        case .high:    return "⏫"
        case .medium:  return "🔼"
        case .low:     return "🔽"
        case .lowest:  return "⏬"
        }
    }

    public var label: String {
        switch self {
        case .highest: return "Highest"
        case .high:    return "High"
        case .medium:  return "Medium"
        case .low:     return "Low"
        case .lowest:  return "Lowest"
        }
    }

    static func from(emoji: String) -> TaskPriority? {
        TaskPriority.allCases.first { $0.emoji == emoji }
    }
}

public struct TaskItem: Equatable, Hashable, Codable, Sendable {
    public var description: String
    /// The raw character inside the checkbox brackets (Obsidian Tasks "status symbol").
    /// What it means is `status`: see `TasksPluginSettings.status(for:)`.
    public var statusSymbol: String
    /// What the checkbox means, like the Tasks plugin's status type. Set from the plugin's
    /// status settings (`TasksPluginSettings`) when the vault has them, else from its defaults.
    public var status: Status
    public var priority: TaskPriority?
    public var dueDate: Date?
    public var scheduledDate: Date?
    public var startDate: Date?
    public var doneDate: Date?
    public var createdDate: Date?
    public var recurrence: String?
    public var tags: [String]

    public init(
        description: String,
        isDone: Bool = false,
        statusSymbol: String? = nil,
        status: Status? = nil,
        priority: TaskPriority? = nil,
        dueDate: Date? = nil,
        scheduledDate: Date? = nil,
        startDate: Date? = nil,
        doneDate: Date? = nil,
        createdDate: Date? = nil,
        recurrence: String? = nil,
        tags: [String] = []
    ) {
        self.description = description
        let symbol = statusSymbol ?? (isDone ? "x" : " ")
        self.statusSymbol = symbol
        self.status = status ?? TasksPluginSettings.defaults.status(for: symbol)
        self.priority = priority
        self.dueDate = dueDate
        self.scheduledDate = scheduledDate
        self.startDate = startDate
        self.doneDate = doneDate
        self.createdDate = createdDate
        self.recurrence = recurrence
        self.tags = tags
    }

    /// The Tasks plugin's status types (`StatusType`), without its internal `EMPTY`.
    public enum Status: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
        case todo = "TODO"
        case inProgress = "IN_PROGRESS"
        case onHold = "ON_HOLD"
        case done = "DONE"
        case cancelled = "CANCELLED"
        case nonTask = "NON_TASK"
    }

    /// Checked off (status type DONE).
    public var isDone: Bool { status == .done }

    /// Cancelled (status type CANCELLED): no longer needs doing, but not checked off.
    public var isCancelled: Bool { status == .cancelled }

    /// True when the task still needs attention: what the Tasks plugin's `not done` matches
    /// (its `Task.isDone` counts DONE, CANCELLED and NON_TASK as done).
    public var isActionable: Bool { status == .todo || status == .inProgress || status == .onHold }
}

/// A task paired with its 0-based line number in a markdown file — the line number doubles as a
/// stable identity for UI lists and is what a future write path would use to edit the line in place.
public struct LocatedTask: Equatable, Hashable, Sendable, Identifiable {
    public let lineNumber: Int
    public let task: TaskItem

    public var id: Int { lineNumber }

    public init(lineNumber: Int, task: TaskItem) {
        self.lineNumber = lineNumber
        self.task = task
    }
}

/// Emoji vocabulary for the Obsidian Tasks plugin date/metadata tokens.
public enum TaskEmoji {
    public static let due       = "📅"
    public static let scheduled = "⏳"
    public static let start     = "🛫"
    public static let done      = "✅"
    public static let created   = "➕"
    public static let recurrence = "🔁"
}
