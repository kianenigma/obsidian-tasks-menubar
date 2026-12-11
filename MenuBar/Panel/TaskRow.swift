import SwiftUI
import VaultKit

struct TaskRow: View {
    let task: IndexedTask
    /// Show the note's name on the right (query results, which come from anywhere in the vault).
    let showsSource: Bool
    /// Indent the row by the task's nesting level (tasks written in the note itself).
    var indentsByNesting = false
    /// "Today" for relative dates.
    let now: Date
    /// The highlighted row: moved by ↑ / ↓ and by the mouse, opened by ↩.
    var isHighlighted = false
    /// The mouse entered the row.
    var onHover: () -> Void = {}
    let onOpen: () -> Void
    let onShowInFinder: () -> Void

    private var item: TaskItem { task.task }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: symbolName)
                    .foregroundStyle(isClosed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .font(.callout)
                Text(item.description)
                    .font(.body)
                    .strikethrough(isClosed)
                    .foregroundStyle(isClosed ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let priority = item.priority {
                    Text(priority.emoji).font(.caption).fixedSize().opacity(isClosed ? 0.5 : 1)
                }
                ForEach(dates, id: \.kind) { date in
                    DateLabel(date: date, now: now, isPlain: isClosed)
                }
                Spacer(minLength: 6)
                trailingMetadata
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .padding(.leading, indentsByNesting ? CGFloat(task.nestingLevel) * 18 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { onHover() } }
        .contextMenu { contextMenu }
        .help("Open \(task.filename) in Obsidian")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens in Obsidian")
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
    }

    /// Right-click menu. Read-only, like the rest of the app: nothing here writes to the vault.
    @ViewBuilder
    private var contextMenu: some View {
        Button("Open in Obsidian", action: onOpen)
        Divider()
        Button("Copy Task Text") { copy(item.description) }
        Button("Copy Task Line") { copy(task.markdownLine) }
        Divider()
        Button("Show Note in Finder", action: onShowInFinder)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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

    private var background: Color {
        isHighlighted ? Color.accentColor.opacity(0.2) : Color.clear
    }

    /// Done or cancelled: a query without `not done` lists these too, so they must not look open.
    private var isClosed: Bool { !item.isActionable }

    private var symbolName: String {
        switch item.status {
        case .todo: return "square"
        case .inProgress: return "circle.lefthalf.filled"
        case .onHold: return "pause.circle"
        case .done: return "checkmark.square.fill"
        case .cancelled, .nonTask: return "xmark.square"
        }
    }

    private var statusName: String {
        switch item.status {
        case .todo: return "To do"
        case .inProgress: return "In progress"
        case .onHold: return "On hold"
        case .done: return "Done"
        case .cancelled: return "Cancelled"
        case .nonTask: return "Not a task"
        }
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
        var parts = [statusName, item.description]
        if let priority = item.priority { parts.append("\(priority.label.lowercased()) priority") }
        parts += dates.map { date in
            let relative = RelativeDate.describe(date.date, as: date.kind.relativeKind, now: now)
            return "\(date.kind.spokenName) \(relative.text.lowercased())"
        }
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

        var relativeKind: RelativeDate.Kind {
            switch self {
            case .start: return .start
            case .scheduled: return .scheduled
            case .due: return .due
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

/// "Today", "Tomorrow", "Friday", "3 days overdue" or "Dec 18". An overdue due date is red and
/// one due today is in the accent colour; other dates are grey. The full date is in the tooltip.
private struct DateLabel: View {
    let date: TaskDate
    let now: Date
    /// A done or cancelled task's dates: the plain date ("Dec 5"), not "3 days overdue", and no
    /// red or today highlight.
    var isPlain = false

    var body: some View {
        let relative = RelativeDate.describe(date.date, as: date.kind.relativeKind, now: now)
        HStack(spacing: 2) {
            Image(systemName: date.kind.symbol).imageScale(.small)
            Text(isPlain ? MenuBarDate.short(date.date) : relative.text)
        }
        .font(.caption.weight(!isPlain && (relative.isOverdue || (date.kind == .due && relative.isToday)) ? .semibold : .regular))
        .foregroundStyle(color(relative))
        .fixedSize()
        .help("\(date.kind.spokenName.capitalized) \(MenuBarDate.spoken(date.date))")
    }

    private func color(_ relative: RelativeDate.Description) -> AnyShapeStyle {
        if isPlain { return AnyShapeStyle(.tertiary) }
        if relative.isOverdue { return AnyShapeStyle(Color.red) }
        if date.kind == .due, relative.isToday { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(.secondary)
    }
}

enum MenuBarDate {
    /// Task dates are stored as midnight UTC of their day, so they're formatted in UTC.
    private static let spokenFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter
    }()

    private static let shortFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    static func spoken(_ date: Date) -> String { spokenFormatter.string(from: date) }

    /// "Dec 5", for dates that need no "overdue" or "in 3 days".
    static func short(_ date: Date) -> String { shortFormatter.string(from: date) }
}
