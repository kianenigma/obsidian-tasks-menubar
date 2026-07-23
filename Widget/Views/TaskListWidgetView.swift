import SwiftUI
import WidgetKit
import VaultKit

enum WidgetDateFormatter {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "MMM d"
        return f
    }()
    static func short(_ d: Date) -> String { formatter.string(from: d) }
}

struct TaskListWidgetView: View {
    let entry: ViewTasksEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if let msg = entry.placeholderMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                ForEach(Array(entry.tasks.prefix(maxRows).enumerated()), id: \.offset) { _, task in
                    WidgetTaskRow(task: task)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.caption2)
                .foregroundStyle(.tint)
            Text(headerTitle)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var headerTitle: String {
        let file = (entry.configuration.relativePath as NSString).lastPathComponent
        if let heading = entry.configuration.heading, !heading.isEmpty {
            return "\(file) · \(heading)"
        }
        return file
    }

    private var maxRows: Int {
        switch family {
        case .systemSmall:      return 3
        case .systemMedium:     return 6
        case .systemLarge:      return 12
        case .systemExtraLarge: return 20
        default:                return 6
        }
    }
}

private struct WidgetTaskRow: View {
    let task: TaskItem

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: task.isDone ? "checkmark.square.fill" : "square")
                .font(.caption)
                .foregroundStyle(task.isDone ? .secondary : .primary)
            Text(task.description)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
                .strikethrough(task.isDone, color: .secondary)
                .foregroundStyle(task.isDone ? .secondary : .primary)
                .layoutPriority(1)
            if let p = task.priority {
                Text(p.emoji).font(.caption2).fixedSize()
            }
            if let due = task.dueDate {
                Text(WidgetDateFormatter.short(due))
                    .font(.caption2)
                    .foregroundStyle(.blue)
                    .fixedSize()
            }
            Spacer(minLength: 0)
        }
    }
}
