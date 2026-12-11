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
    public var isDone: Bool
    /// The raw character inside the checkbox brackets (Obsidian Tasks "status symbol").
    /// ` ` = to-do, `x`/`X` = done, `/` = in progress, `-` = cancelled, anything else = a custom status.
    public var statusSymbol: String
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
        self.isDone = isDone
        self.statusSymbol = statusSymbol ?? (isDone ? "x" : " ")
        self.priority = priority
        self.dueDate = dueDate
        self.scheduledDate = scheduledDate
        self.startDate = startDate
        self.doneDate = doneDate
        self.createdDate = createdDate
        self.recurrence = recurrence
        self.tags = tags
    }

    /// True for cancelled (`-`) tasks — completed in the sense that they no longer need doing,
    /// but distinct from a checked-off `done` task.
    public var isCancelled: Bool { statusSymbol == "-" }

    /// True when the task still needs attention (not done and not cancelled).
    public var isActionable: Bool { !isDone && !isCancelled }

    /// What the checkbox means, for drawing it. A query without `not done` returns done and
    /// cancelled tasks too, and they must not look open.
    public enum Status: Equatable, Sendable {
        case todo, inProgress, done, cancelled
    }

    /// The task's status, read from its checkbox like the Tasks plugin's default statuses:
    /// `x`/`X` done, `-` cancelled, `/` in progress, anything else to do.
    public var status: Status {
        if isDone { return .done }
        if isCancelled { return .cancelled }
        return statusSymbol == "/" ? .inProgress : .todo
    }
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
