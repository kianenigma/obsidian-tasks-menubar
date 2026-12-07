import Foundation

/// One renderable row in a preset's task list. UI-agnostic so the list logic is unit-testable
/// without SwiftUI.
public enum TaskListItem: Identifiable, Equatable, Sendable {
    case heading(text: String, level: Int)
    case literalTask(task: TaskItem, path: String)
    case group(name: String, tasks: [IndexedTask])
    /// A query block that matched nothing.
    case emptyBlock
    /// The query couldn't run (invalid query, JavaScript disabled, engine failure); shown in place
    /// of results, like Obsidian does.
    case queryError(String)

    public var id: String {
        switch self {
        case .heading(let t, let l): return "h\(l):\(t)"
        case .literalTask(let t, _): return "t:\(t.statusSymbol):\(t.description):\(t.dueDate?.timeIntervalSince1970 ?? -1)"
        case .group(let n, let tasks): return "g:\(n):\(tasks.first?.id ?? "∅"):\(tasks.count)"
        case .emptyBlock: return "empty"
        case .queryError(let message): return "e:\(message)"
        }
    }
}

/// Turns a single file's markdown into an ordered list of rows: headings, literal task lines,
/// and `tasks` query blocks resolved by the Tasks plugin's engine. `onlyHeading` restricts output
/// to one section.
public enum TaskListBuilder {
    /// - Returns: the rows, and how many distinct tasks they show (a task listed by two query
    ///   blocks counts once).
    public static func build(
        content: String,
        filePath: String,
        vault: VaultIndex,
        onlyHeading: String?,
        engine: TasksPluginEngine?,
        engineError: String? = nil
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
        var shown = Set<String>()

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
                shown.insert("\(filePath):\(entry.lineNumber)")
            }

            for block in blocks {
                guard let engine else {
                    items.append(.queryError("The Tasks query engine failed to load: \(engineError ?? "unknown error")"))
                    continue
                }
                do {
                    let result = try engine.run(query: block.query, queryFilePath: filePath, vault: vault)
                    if let error = result.error {
                        items.append(.queryError(error))
                    } else if result.taskCount == 0 {
                        items.append(.emptyBlock)
                    } else {
                        for group in result.groups where !group.tasks.isEmpty {
                            items.append(.group(name: group.name, tasks: group.tasks))
                            group.tasks.forEach { shown.insert($0.id) }
                        }
                    }
                } catch {
                    items.append(.queryError(String(describing: error)))
                }
            }
        }
        return (items, shown.count)
    }
}
