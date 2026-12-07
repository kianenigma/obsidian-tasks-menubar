import Foundation

/// The panel's quick filter (⌘F): narrows the rows already on screen by text. It runs on the
/// list a tab produced, not as a Tasks query, so it works the same on every tab.
public enum TaskListFilter {
    /// Keeps the tasks whose description, tags or note name contain every word of `text`
    /// (ignoring case and accents). Headings and group names stay only when a task under them
    /// does. Everything else (query errors, "No matching tasks", a missing heading) is dropped:
    /// it's on the unfiltered list, and while filtering only tasks matter. Blank `text` changes
    /// nothing.
    public static func apply(_ text: String, to items: [TaskListItem]) -> [TaskListItem] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return items }

        var result: [TaskListItem] = []
        // Headings wait here until a task under them matches.
        var pendingHeadings: [(text: String, level: Int)] = []

        func flushHeadings() {
            for heading in pendingHeadings { result.append(.heading(text: heading.text, level: heading.level)) }
            pendingHeadings = []
        }

        for item in items {
            switch item {
            case .heading(let text, let level):
                pendingHeadings.removeAll { $0.level >= level }
                pendingHeadings.append((text, level))
            case .literalTask(let task):
                if matches(task, words) {
                    flushHeadings()
                    result.append(item)
                }
            case .group(let name, let tasks):
                let kept = tasks.filter { matches($0, words) }
                if !kept.isEmpty {
                    flushHeadings()
                    result.append(.group(name: name, tasks: kept))
                }
            case .emptyBlock, .queryError, .headingNotFound:
                continue
            }
        }
        return result
    }

    /// True when every word appears in the task's description, tags or note name.
    public static func matches(_ task: IndexedTask, _ words: [String]) -> Bool {
        let haystack = ([task.task.description, task.filename] + task.task.tags.map { "#" + $0 })
            .joined(separator: " ")
        return words.allSatisfy {
            haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

public extension Array where Element == TaskListItem {
    /// Every task row in display order: what ↑ / ↓ move through.
    var taskRows: [IndexedTask] {
        flatMap { item -> [IndexedTask] in
            switch item {
            case .literalTask(let task): return [task]
            case .group(_, let tasks): return tasks
            default: return []
            }
        }
    }
}
