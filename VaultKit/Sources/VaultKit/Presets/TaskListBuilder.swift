import Foundation

/// One renderable row in a preset's task list. UI-agnostic so the list logic is unit-testable
/// without SwiftUI.
public enum TaskListItem: Identifiable, Equatable {
    case heading(text: String, level: Int)
    case literalTask(task: TaskItem, path: String)
    case group(name: String, tasks: [IndexedTask])
    case emptyBlock
    case unsupported([String])
    /// The Tasks plugin rejected the query; shown instead of results, like Obsidian does.
    case queryError(String)

    public var id: String {
        switch self {
        case .heading(let t, let l): return "h\(l):\(t)"
        case .literalTask(let t, _): return "t:\(t.statusSymbol):\(t.description):\(t.dueDate?.timeIntervalSince1970 ?? -1)"
        case .group(let n, let tasks): return "g:\(n):\(tasks.first?.id ?? "∅"):\(tasks.count)"
        case .emptyBlock: return "empty"
        case .unsupported(let lines): return "u:\(lines.joined(separator: "|"))"
        case .queryError(let message): return "e:\(message)"
        }
    }
}

/// Turns a single file's markdown into an ordered list of rows: headings, literal task lines,
/// and resolved `tasks` query groups. `onlyHeading` restricts output to one section.
public enum TaskListBuilder {
    public static func build(
        content: String,
        filePath: String,
        allTasks: [IndexedTask],
        onlyHeading: String?,
        pluginEngine: TasksPluginEngine? = nil
    ) -> (items: [TaskListItem], count: Int) {
        let doc = MarkdownDocument(content: content)
        let headings = doc.headings()
        let literalByHeading = Dictionary(
            grouping: doc.indexedTasks().filter { $0.task.isActionable },
            by: { $0.heading }
        )
        let queriesByHeading = Dictionary(grouping: doc.taskQueryBlocks(), by: { $0.heading })

        var sectionOrder: [String?] = [nil]
        for h in headings where !sectionOrder.contains(h.text) { sectionOrder.append(h.text) }

        var items: [TaskListItem] = []
        var count = 0

        for section in sectionOrder {
            if let onlyHeading, section != onlyHeading { continue }
            let literal = (literalByHeading[section] ?? []).sorted { $0.lineNumber < $1.lineNumber }
            let blocks = queriesByHeading[section] ?? []
            guard !literal.isEmpty || !blocks.isEmpty else { continue }

            if let name = section {
                let level = headings.first { $0.text == name }?.level ?? 2
                items.append(.heading(text: name, level: level))
            }

            for entry in literal {
                items.append(.literalTask(task: entry.task, path: filePath))
                count += 1
            }

            for block in blocks {
                if let pluginEngine {
                    // The Tasks plugin's own engine: exact Obsidian semantics, no "not applied" lines.
                    do {
                        let result = try pluginEngine.run(query: block.query, queryFilePath: filePath, allTasks: allTasks)
                        if let error = result.error {
                            items.append(.queryError(error))
                        } else if result.taskCount == 0 {
                            items.append(.emptyBlock)
                        } else {
                            for group in result.groups where !group.tasks.isEmpty {
                                items.append(.group(name: group.name, tasks: group.tasks))
                                count += group.tasks.count
                            }
                        }
                    } catch {
                        items.append(.queryError(String(describing: error)))
                    }
                    continue
                }
                let query = TasksQuery.parse(block.query)
                let groups = query.apply(to: allTasks).filter { !$0.tasks.isEmpty }
                if groups.isEmpty {
                    items.append(.emptyBlock)
                } else {
                    for group in groups {
                        items.append(.group(name: group.name, tasks: group.tasks))
                        count += group.tasks.count
                    }
                }
                if !query.unsupportedLines.isEmpty {
                    items.append(.unsupported(query.unsupportedLines))
                }
            }
        }
        return (items, count)
    }
}
