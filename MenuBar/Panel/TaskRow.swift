import SwiftUI
import VaultKit

struct TaskRow: View {
    let task: IndexedTask
    /// Show the note's name on the right (query results, which come from anywhere in the vault).
    let showsSource: Bool
    /// Indent the row by the task's nesting level (tasks written in the note itself).
    var indentsByNesting = false
    let onOpen: () -> Void

    @State private var hovering = false

    private var item: TaskItem { task.task }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: symbolName)
                    .foregroundStyle(.tint)
                    .font(.callout)
                Text(item.description)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let priority = item.priority {
                    Text(priority.emoji).font(.caption).fixedSize()
                }
                ForEach(dates, id: \.kind) { date in
                    DateLabel(date: date)
                }
                Spacer(minLength: 6)
                trailingMetadata
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .padding(.leading, indentsByNesting ? CGFloat(task.nestingLevel) * 18 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(task.filename) in Obsidian")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens in Obsidian")
        .accessibilityAddTraits(.isButton)
    }

    /// The note's name (query results) or the task's tags (tasks from the tab's own note). The
    /// description gives way first: this column keeps its natural width (up to 150pt, then it
    /// truncates) and never shrinks below 60pt, so a file name can't be squeezed to "2…d".
    @ViewBuilder
    private var trailingMetadata: some View {
        if showsSource {
            TrailingLabel(text: task.filename, textStyle: .caption2, truncation: .middle)
                .foregroundStyle(.tertiary)
        } else if !item.tags.isEmpty {
            TrailingLabel(text: item.tags.map { "#\($0)" }.joined(separator: " "), textStyle: .caption1, truncation: .tail)
                .foregroundStyle(.purple)
        }
    }

    private var symbolName: String {
        item.statusSymbol == "/" ? "circle.lefthalf.filled" : "square"
    }

    /// Start, scheduled and due, in the order the Tasks plugin shows them.
    private var dates: [TaskDate] {
        [
            item.startDate.map { TaskDate(kind: .start, date: $0) },
            item.scheduledDate.map { TaskDate(kind: .scheduled, date: $0) },
            item.dueDate.map { TaskDate(kind: .due, date: $0) },
        ].compactMap { $0 }
    }

    private var accessibilityLabel: String {
        var parts = [item.statusSymbol == "/" ? "In progress" : "To do", item.description]
        if let priority = item.priority { parts.append("\(priority.label.lowercased()) priority") }
        parts += dates.map { "\($0.kind.spokenName) \(MenuBarDate.spoken($0.date))" }
        if !item.tags.isEmpty { parts.append("tags " + item.tags.joined(separator: ", ")) }
        parts.append("in \(task.filename)")
        return parts.joined(separator: ", ")
    }
}

struct TaskDate {
    enum Kind: String {
        case start, scheduled, due

        var symbol: String {
            switch self {
            case .start: return "airplane.departure"
            case .scheduled: return "hourglass"
            case .due: return "calendar"
            }
        }

        var spokenName: String {
            switch self {
            case .start: return "starts"
            case .scheduled: return "scheduled"
            case .due: return "due"
            }
        }
    }

    let kind: Kind
    let date: Date
}

/// One line of trailing text that keeps its natural width up to `maxWidth`, truncating beyond
/// that, and is laid out before the description so it never gets squeezed below `minWidth`.
private struct TrailingLabel: View {
    let text: String
    let textStyle: NSFont.TextStyle
    let truncation: Text.TruncationMode
    var minWidth: CGFloat = 60
    var maxWidth: CGFloat = 150

    var body: some View {
        let natural = (text as NSString).size(withAttributes: [.font: NSFont.preferredFont(forTextStyle: textStyle)]).width
        let width = min(maxWidth, ceil(natural) + 2)
        Text(text)
            .font(Font(NSFont.preferredFont(forTextStyle: textStyle)))
            .lineLimit(1)
            .truncationMode(truncation)
            .frame(minWidth: min(minWidth, width), maxWidth: width, alignment: .trailing)
            .layoutPriority(1)
    }
}

private struct DateLabel: View {
    let date: TaskDate

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: date.kind.symbol).imageScale(.small)
            Text(MenuBarDate.short(date.date))
        }
        .font(.caption)
        .foregroundStyle(date.kind == .due ? Color.blue : Color.secondary)
        .fixedSize()
        .help("\(date.kind.spokenName.capitalized) \(MenuBarDate.spoken(date.date))")
    }
}

enum MenuBarDate {
    /// Task dates are stored as midnight UTC of their day, so they're formatted in UTC.
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static let spokenFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    static func short(_ date: Date) -> String { formatter.string(from: date) }

    static func spoken(_ date: Date) -> String { spokenFormatter.string(from: date) }
}
