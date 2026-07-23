import Foundation

public enum TaskRenderer {
    /// Serialize a `TaskItem` to a single markdown line in canonical Tasks-plugin order:
    /// `- [ ] <description> [#tags] [priority] [🔁 rec] [➕ created] [🛫 start] [⏳ scheduled] [📅 due] [✅ done]`
    public static func render(_ task: TaskItem) -> String {
        var parts: [String] = []
        let symbol = task.statusSymbol.isEmpty ? (task.isDone ? "x" : " ") : task.statusSymbol
        parts.append("- [\(symbol)]")

        var body = task.description.trimmingCharacters(in: .whitespaces)
        if !task.tags.isEmpty {
            let tagString = task.tags.map { "#\($0)" }.joined(separator: " ")
            body = body.isEmpty ? tagString : "\(body) \(tagString)"
        }
        if !body.isEmpty { parts.append(body) }

        if let p = task.priority { parts.append(p.emoji) }
        if let r = task.recurrence, !r.isEmpty {
            parts.append("\(TaskEmoji.recurrence) \(r)")
        }
        if let d = task.createdDate { parts.append("\(TaskEmoji.created) \(format(d))") }
        if let d = task.startDate { parts.append("\(TaskEmoji.start) \(format(d))") }
        if let d = task.scheduledDate { parts.append("\(TaskEmoji.scheduled) \(format(d))") }
        if let d = task.dueDate { parts.append("\(TaskEmoji.due) \(format(d))") }
        if let d = task.doneDate { parts.append("\(TaskEmoji.done) \(format(d))") }

        return parts.joined(separator: " ")
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func format(_ date: Date) -> String { dateFormatter.string(from: date) }
}
