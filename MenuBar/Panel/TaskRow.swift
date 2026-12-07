import SwiftUI
import VaultKit

struct TaskRow: View {
    let description: String
    let task: TaskItem
    let source: String?
    let onOpen: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: symbolName)
                    .foregroundStyle(.tint)
                    .font(.callout)
                Text(description)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                if let priority = task.priority {
                    Text(priority.emoji).font(.caption).fixedSize()
                }
                if let due = task.dueDate {
                    Text(MenuBarDate.short(due))
                        .font(.caption)
                        .foregroundStyle(.blue)
                        .fixedSize()
                }
                Spacer(minLength: 6)
                trailingMetadata
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(source ?? "this file") in Obsidian")
    }

    @ViewBuilder
    private var trailingMetadata: some View {
        if let source {
            Text(source)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 150, alignment: .trailing)
        } else if !task.tags.isEmpty {
            Text(task.tags.map { "#\($0)" }.joined(separator: " "))
                .font(.caption)
                .foregroundStyle(.purple)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 150, alignment: .trailing)
        }
    }

    private var symbolName: String {
        task.statusSymbol == "/" ? "circle.lefthalf.filled" : "square"
    }
}

enum MenuBarDate {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    static func short(_ date: Date) -> String { formatter.string(from: date) }
}
