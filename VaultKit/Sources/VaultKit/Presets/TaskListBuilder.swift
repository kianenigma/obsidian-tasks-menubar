import Foundation

/// One renderable row in a preset's task list. UI-agnostic so the list logic is unit-testable
/// without SwiftUI.
public enum TaskListItem: Identifiable, Equatable, Sendable {
    case heading(text: String, level: Int)
    /// A task line written in the note itself (not a query result), with its nesting level.
    case literalTask(IndexedTask)
    case group(name: String, tasks: [IndexedTask])
    /// A query block that matched nothing.
    case emptyBlock
    /// The query couldn't run (invalid query, JavaScript disabled, engine failure); shown in place
    /// of results, like Obsidian does.
    case queryError(String)
    /// The tab is limited to a heading the note doesn't have (renamed, deleted or mistyped).
    case headingNotFound(heading: String, file: String)

    public var id: String {
        switch self {
        case .heading(let t, let l): return "h\(l):\(t)"
        case .literalTask(let t): return "t:\(t.id)"
        case .group(let n, let tasks): return "g:\(n):\(tasks.first?.id ?? "∅"):\(tasks.count)"
        case .emptyBlock: return "empty"
        case .queryError(let message): return "e:\(message)"
        case .headingNotFound(let heading, let file): return "nh:\(file)#\(heading)"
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
        if let onlyHeading, !headings.contains(where: { $0.text == onlyHeading }) {
            return ([.headingNotFound(heading: onlyHeading, file: filePath)], 0)
        }
        let literalByHeading = Dictionary(
            grouping: doc.indexedTasks().compactMap { found in
                vault.tasksPluginSettings.task(found.task, line: found.line).map {
                    IndexedTask(
                        task: $0, path: filePath, heading: found.heading,
                        lineNumber: found.lineNumber, line: found.line, nestingLevel: found.nestingLevel
                    )
                }
            }.filter { $0.task.isActionable },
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
                items.append(.literalTask(entry))
                shown.insert(entry.id)
            }

            for block in blocks {
                guard let engine else {
                    items.append(.queryError("The Tasks query engine failed to load: \(engineError ?? "unknown error")"))
                    continue
                }
                items += rows(query: block.query, queryFilePath: filePath, vault: vault, engine: engine, shown: &shown)
            }
        }
        return (items, shown.count)
    }

    /// Rows for a query tab: one Tasks query run against the whole vault, as if it were a
    /// ```` ```tasks ```` block in a note at `queryFilePath`.
    public static func build(
        query: String,
        queryFilePath: String = queryTabFilePath,
        vault: VaultIndex,
        engine: TasksPluginEngine?,
        engineError: String? = nil
    ) -> (items: [TaskListItem], count: Int) {
        guard let engine else {
            return ([.queryError("The Tasks query engine failed to load: \(engineError ?? "unknown error")")], 0)
        }
        var shown = Set<String>()
        let items = rows(query: query, queryFilePath: queryFilePath, vault: vault, engine: engine, shown: &shown)
        return (items, shown.count)
    }

    /// Rows for the automatic due tab (`Preset.dueTab`): exactly the tasks the menu-bar count
    /// counts, grouped into "Overdue" and "Due today", oldest due date first. Worked out in Swift
    /// from the same rule as the count (not by the Tasks engine), so the two always agree.
    public static func buildDueTab(
        vault: VaultIndex,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (items: [TaskListItem], count: Int) {
        let tasks = vault.overdueOrDueTodayTasks(now: now, calendar: calendar).sorted { a, b in
            let (dueA, dueB) = (a.task.dueDate ?? .distantPast, b.task.dueDate ?? .distantPast)
            if dueA != dueB { return dueA < dueB }
            if a.path != b.path { return a.path.localizedStandardCompare(b.path) == .orderedAscending }
            return a.lineNumber < b.lineNumber
        }
        let isToday = { (task: IndexedTask) in
            task.task.dueDate.map { RelativeDate.daysFromToday(to: $0, now: now, calendar: calendar) == 0 } ?? false
        }
        let overdue = tasks.filter { !isToday($0) }
        let today = tasks.filter(isToday)
        var items: [TaskListItem] = []
        if !overdue.isEmpty { items.append(.group(name: "Overdue", tasks: overdue)) }
        if !today.isEmpty { items.append(.group(name: "Due today", tasks: today)) }
        return (items, tasks.count)
    }

    /// The note a query tab's query pretends to live in. Placeholders such as
    /// `{{query.file.path}}` and `this file` resolve against it; it isn't in any vault, so
    /// `path includes {{query.file.path}}` matches nothing rather than some real note.
    public static let queryTabFilePath = "Obsidian Tasks Menubar query.md"

    private static func rows(
        query: String,
        queryFilePath: String,
        vault: VaultIndex,
        engine: TasksPluginEngine,
        shown: inout Set<String>
    ) -> [TaskListItem] {
        do {
            let result = try engine.run(query: query, queryFilePath: queryFilePath, vault: vault)
            if let error = result.error { return [.queryError(error)] }
            if result.taskCount == 0 { return [.emptyBlock] }
            var items: [TaskListItem] = []
            for group in result.groups where !group.tasks.isEmpty {
                items.append(.group(name: group.name, tasks: group.tasks))
                group.tasks.forEach { shown.insert($0.id) }
            }
            return items
        } catch {
            return [.queryError(String(describing: error))]
        }
    }
}
