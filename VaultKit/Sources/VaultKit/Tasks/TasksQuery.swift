import Foundation

/// A resolved bucket of tasks. `name` is empty when the query has no `group by`.
public struct TaskGroup: Sendable, Equatable, Identifiable {
    public let name: String
    public let tasks: [IndexedTask]
    public var id: String { name }
    public init(name: String, tasks: [IndexedTask]) {
        self.name = name
        self.tasks = tasks
    }
}

/// A native, offline reimplementation of the *common subset* of the Obsidian Tasks query language,
/// enough to resolve real dashboards: `path/filename/description includes`, `done`, date presence and
/// comparisons, `priority is [not] none|<level>|above|below`, `tag includes`, `sort by`, `group by`
/// (one level) and `limit`. Lines it doesn't understand (boolean `AND/OR`, `filter by function`, …)
/// are collected in `unsupportedLines` so the UI can say so instead of silently returning wrong tasks.
public struct TasksQuery: Sendable {
    private let filters: [Filter]
    private let sorts: [Sort]
    private let group: Group?
    private let limit: Int?
    public let unsupportedLines: [String]

    public var hasContent: Bool {
        !filters.isEmpty || !sorts.isEmpty || group != nil || limit != nil
    }

    // MARK: Parsing

    public static func parse(_ text: String) -> TasksQuery {
        var filters: [Filter] = []
        var sorts: [Sort] = []
        var group: Group?
        var limit: Int?
        var unsupported: [String] = []

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            guard !isPresentationLine(line) else { continue }

            if let filter = Filter.parse(line) {
                filters.append(filter)
            } else if line.lowercased().hasPrefix("sort by ") {
                if let sort = Sort.parse(String(line.dropFirst("sort by ".count))) {
                    sorts.append(sort)
                } else {
                    unsupported.append(line)
                }
            } else if line.lowercased().hasPrefix("group by ") {
                if let parsed = Group.parse(String(line.dropFirst("group by ".count))) {
                    if group == nil { group = parsed } else { unsupported.append(line) }
                } else {
                    unsupported.append(line)
                }
            } else if let n = parseLimit(line) {
                limit = n
            } else {
                unsupported.append(line)
            }
        }

        return TasksQuery(filters: filters, sorts: sorts, group: group, limit: limit, unsupportedLines: unsupported)
    }

    // MARK: Application

    public func apply(to tasks: [IndexedTask], today: Date = Date()) -> [TaskGroup] {
        let reference = QueryDate.dayStart(today)
        var matched = tasks.filter { task in filters.allSatisfy { $0.matches(task, reference: reference) } }

        matched.sort { lhs, rhs in less(lhs, rhs) }

        if let limit, matched.count > limit {
            matched = Array(matched.prefix(limit))
        }

        guard let group else {
            return [TaskGroup(name: "", tasks: matched)]
        }
        return group.buckets(from: matched)
    }

    // MARK: Sorting

    private func less(_ lhs: IndexedTask, _ rhs: IndexedTask) -> Bool {
        for sort in sorts {
            let order = sort.field.compare(lhs, rhs)
            guard order != .orderedSame else { continue }
            let ascending = order == .orderedAscending
            return sort.reverse ? !ascending : ascending
        }
        // Default: highest priority first, then earliest due, then file order.
        let byPriority = SortField.priority.compare(lhs, rhs)
        if byPriority != .orderedSame { return byPriority == .orderedAscending }
        let byDue = SortField.due.compare(lhs, rhs)
        if byDue != .orderedSame { return byDue == .orderedAscending }
        if lhs.path != rhs.path { return lhs.path < rhs.path }
        return lhs.lineNumber < rhs.lineNumber
    }
}

// MARK: - Filters

private enum Filter: Sendable {
    case done(Bool)
    case hasDue(Bool), hasScheduled(Bool), hasStart(Bool)
    case dueCompare(QueryDate.Comparison, QueryDate.Spec)
    case scheduledCompare(QueryDate.Comparison, QueryDate.Spec)
    case startCompare(QueryDate.Comparison, QueryDate.Spec)
    case priorityNone(Bool)
    case priorityIs(TaskPriority)
    case priorityAbove(TaskPriority)
    case priorityBelow(TaskPriority)
    case pathIncludes(String, negate: Bool)
    case filenameIncludes(String, negate: Bool)
    case descriptionIncludes(String, negate: Bool)
    case tagIncludes(String, negate: Bool)
    case recurring(Bool)

    func matches(_ item: IndexedTask, reference: Date) -> Bool {
        let t = item.task
        switch self {
        // Tasks-plugin semantics: `done` matches DONE and CANCELLED status types; `not done` matches
        // TODO and IN_PROGRESS (and custom statuses, which default to TODO).
        case .done(let want): return !t.isActionable == want
        case .hasDue(let want): return (t.dueDate != nil) == want
        case .hasScheduled(let want): return (t.scheduledDate != nil) == want
        case .hasStart(let want): return (t.startDate != nil) == want
        case .dueCompare(let cmp, let spec): return cmp.matches(t.dueDate, spec.date(reference: reference))
        case .scheduledCompare(let cmp, let spec): return cmp.matches(t.scheduledDate, spec.date(reference: reference))
        // Tasks-plugin semantics: a task with no start date always matches a `starts` filter.
        case .startCompare(let cmp, let spec): return t.startDate == nil || cmp.matches(t.startDate, spec.date(reference: reference))
        case .priorityNone(let want): return (t.priority == nil) == want
        case .priorityIs(let p): return t.priority == p
        case .priorityAbove(let p): return PriorityRank.of(t.priority) > PriorityRank.of(p)
        case .priorityBelow(let p): return PriorityRank.of(t.priority) < PriorityRank.of(p)
        case .pathIncludes(let s, let negate): return item.path.localizedCaseInsensitiveContains(s) != negate
        case .filenameIncludes(let s, let negate): return item.filename.localizedCaseInsensitiveContains(s) != negate
        case .descriptionIncludes(let s, let negate): return t.description.localizedCaseInsensitiveContains(s) != negate
        case .tagIncludes(let s, let negate):
            let needle = s.hasPrefix("#") ? String(s.dropFirst()) : s
            let has = t.tags.contains { $0.localizedCaseInsensitiveContains(needle) }
            return has != negate
        case .recurring(let want): return (t.recurrence != nil) == want
        }
    }

    static func parse(_ line: String) -> Filter? {
        let lower = line.lowercased()

        switch lower {
        case "done": return .done(true)
        case "not done": return .done(false)
        case "has due date": return .hasDue(true)
        case "no due date": return .hasDue(false)
        case "has scheduled date": return .hasScheduled(true)
        case "no scheduled date": return .hasScheduled(false)
        case "has start date": return .hasStart(true)
        case "no start date": return .hasStart(false)
        case "is recurring": return .recurring(true)
        case "is not recurring": return .recurring(false)
        case "priority is none": return .priorityNone(true)
        case "priority is not none": return .priorityNone(false)
        default: break
        }

        if lower.hasPrefix("priority is above "), let p = priority(after: "priority is above ", in: line) {
            return .priorityAbove(p)
        }
        if lower.hasPrefix("priority is below "), let p = priority(after: "priority is below ", in: line) {
            return .priorityBelow(p)
        }
        if lower.hasPrefix("priority is "), let p = priority(after: "priority is ", in: line) {
            return .priorityIs(p)
        }

        if let f = dateFilter(lower, keyword: "due", make: Filter.dueCompare, has: Filter.hasDue) { return f }
        if let f = dateFilter(lower, keyword: "scheduled", make: Filter.scheduledCompare, has: Filter.hasScheduled) { return f }
        if let f = dateFilter(lower, keyword: "starts", make: Filter.startCompare, has: nil) { return f }

        if let f = textFilter(line, lower, keyword: "path", make: Filter.pathIncludes) { return f }
        if let f = textFilter(line, lower, keyword: "filename", make: Filter.filenameIncludes) { return f }
        if let f = textFilter(line, lower, keyword: "description", make: Filter.descriptionIncludes) { return f }
        if let f = tagFilter(line, lower) { return f }

        return nil
    }

    private static func priority(after prefix: String, in line: String) -> TaskPriority? {
        let name = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces).lowercased()
        switch name {
        case "highest": return .highest
        case "high": return .high
        case "medium": return .medium
        case "low": return .low
        case "lowest": return .lowest
        default: return nil
        }
    }

    private static func dateFilter(
        _ lower: String,
        keyword: String,
        make: (QueryDate.Comparison, QueryDate.Spec) -> Filter,
        has: ((Bool) -> Filter)?
    ) -> Filter? {
        guard lower.hasPrefix(keyword + " ") else { return nil }
        let rest = String(lower.dropFirst(keyword.count + 1)).trimmingCharacters(in: .whitespaces)
        for (word, cmp) in [("before ", QueryDate.Comparison.before), ("after ", .after), ("on ", .on)] {
            if rest.hasPrefix(word), let spec = QueryDate.spec(String(rest.dropFirst(word.count))) {
                return make(cmp, spec)
            }
        }
        if let spec = QueryDate.spec(rest) { return make(.on, spec) }
        return nil
    }

    private static func textFilter(
        _ line: String,
        _ lower: String,
        keyword: String,
        make: (String, Bool) -> Filter
    ) -> Filter? {
        if lower.hasPrefix(keyword + " does not include ") {
            let value = String(line.dropFirst((keyword + " does not include ").count)).trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : make(value, true)
        }
        if lower.hasPrefix(keyword + " includes ") {
            let value = String(line.dropFirst((keyword + " includes ").count)).trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : make(value, false)
        }
        return nil
    }

    private static func tagFilter(_ line: String, _ lower: String) -> Filter? {
        for (phrase, negate) in [("tags do not include ", true), ("tag does not include ", true), ("tags include ", false), ("tag includes ", false)] {
            if lower.hasPrefix(phrase) {
                let value = String(line.dropFirst(phrase.count)).trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : .tagIncludes(value, negate: negate)
            }
        }
        return nil
    }
}

// MARK: - Sorting

private enum SortField: Sendable {
    case due, scheduled, start, created, done, priority, description, path, filename, weekdayOfDue

    func compare(_ lhs: IndexedTask, _ rhs: IndexedTask) -> ComparisonResult {
        switch self {
        case .due: return QueryDate.compareOptional(lhs.task.dueDate, rhs.task.dueDate)
        case .scheduled: return QueryDate.compareOptional(lhs.task.scheduledDate, rhs.task.scheduledDate)
        case .start: return QueryDate.compareOptional(lhs.task.startDate, rhs.task.startDate)
        case .created: return QueryDate.compareOptional(lhs.task.createdDate, rhs.task.createdDate)
        case .done: return QueryDate.compareOptional(lhs.task.doneDate, rhs.task.doneDate)
        case .priority:
            let l = PriorityRank.of(lhs.task.priority), r = PriorityRank.of(rhs.task.priority)
            return l == r ? .orderedSame : (l > r ? .orderedAscending : .orderedDescending)
        case .description:
            return lhs.task.description.localizedCaseInsensitiveCompare(rhs.task.description)
        case .path:
            return lhs.path.localizedCaseInsensitiveCompare(rhs.path)
        case .filename:
            return lhs.filename.localizedCaseInsensitiveCompare(rhs.filename)
        case .weekdayOfDue:
            return QueryDate.compareOptionalStrings(QueryDate.weekday(lhs.task.dueDate), QueryDate.weekday(rhs.task.dueDate))
        }
    }
}

private struct Sort: Sendable {
    let field: SortField
    let reverse: Bool

    static func parse(_ text: String) -> Sort? {
        var body = text.trimmingCharacters(in: .whitespaces)
        var reverse = false
        if body.lowercased().hasSuffix(" reverse") {
            reverse = true
            body = String(body.dropLast(" reverse".count)).trimmingCharacters(in: .whitespaces)
        }
        let lower = body.lowercased()

        if lower.hasPrefix("function") {
            if lower.contains("due") && (lower.contains("dddd") || lower.contains("ddd")) {
                return Sort(field: .weekdayOfDue, reverse: reverse)
            }
            return nil
        }

        let field: SortField?
        switch lower {
        case "due": field = .due
        case "scheduled": field = .scheduled
        case "start": field = .start
        case "created": field = .created
        case "done": field = .done
        case "priority": field = .priority
        case "description": field = .description
        case "path": field = .path
        case "filename": field = .filename
        default: field = nil
        }
        return field.map { Sort(field: $0, reverse: reverse) }
    }
}

// MARK: - Grouping

private enum Group: Sendable {
    case due, scheduled, start, priority, path, folder, filename, heading, status
    /// `group by function task.file.path` / `task.file.filename`: the raw values, `.md` included.
    case rawPath, rawFilename

    static func parse(_ text: String) -> Group? {
        let lower = text.trimmingCharacters(in: .whitespaces).lowercased()
        if lower.hasPrefix("function") {
            if lower.contains("file.path") { return .rawPath }
            if lower.contains("file.folder") { return .folder }
            if lower.contains("filenamewithoutextension") { return .filename }
            if lower.contains("file.name") || lower.contains("filename") { return .rawFilename }
            return nil
        }
        switch lower {
        case "due": return .due
        case "scheduled": return .scheduled
        case "start": return .start
        case "priority": return .priority
        case "path": return .path
        case "folder": return .folder
        case "filename": return .filename
        case "heading": return .heading
        case "status": return .status
        default: return nil
        }
    }

    func buckets(from tasks: [IndexedTask]) -> [TaskGroup] {
        var order: [String] = []
        var byKey: [String: [IndexedTask]] = [:]
        for task in tasks {
            let key = keyLabel(for: task)
            if byKey[key] == nil { order.append(key); byKey[key] = [] }
            byKey[key]?.append(task)
        }
        order.sort(by: keyOrdering)
        return order.map { TaskGroup(name: $0, tasks: byKey[$0] ?? []) }
    }

    private func keyLabel(for task: IndexedTask) -> String {
        switch self {
        case .due: return dateLabel(task.task.dueDate, empty: "No due date")
        case .scheduled: return dateLabel(task.task.scheduledDate, empty: "No scheduled date")
        case .start: return dateLabel(task.task.startDate, empty: "No start date")
        case .priority: return "\(task.task.priority?.label ?? "Normal") priority"
        // Like the Tasks plugin, path and filename groups drop the `.md` extension.
        case .path: return Self.droppingMarkdownExtension(task.path)
        case .folder: return task.folder == "/" ? "/" : task.folder + "/"
        case .filename: return Self.droppingMarkdownExtension(task.filename)
        case .rawPath: return task.path
        case .rawFilename: return task.filename
        case .heading: return task.heading ?? "(no heading)"
        // The Tasks plugin groups by status *type* here: done + cancelled vs everything else.
        case .status: return task.task.isActionable ? "Todo" : "Done"
        }
    }

    private static func droppingMarkdownExtension(_ name: String) -> String {
        name.lowercased().hasSuffix(".md") ? String(name.dropLast(3)) : name
    }

    private func keyOrdering(_ lhs: String, _ rhs: String) -> Bool {
        switch self {
        case .priority:
            return priorityOrder(lhs) < priorityOrder(rhs)
        default:
            // Push the "empty" bucket (starts with "No " / "(") to the end; else alphabetical.
            let le = isEmptyBucket(lhs), re = isEmptyBucket(rhs)
            if le != re { return !le }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
    }

    private func dateLabel(_ date: Date?, empty: String) -> String {
        guard let date else { return empty }
        return "\(QueryDate.iso(date)) \(QueryDate.weekday(date) ?? "")"
    }


    private func isEmptyBucket(_ label: String) -> Bool {
        label.hasPrefix("No ") || label.hasPrefix("(") || label == "None"
    }

    private func priorityOrder(_ label: String) -> Int {
        switch label {
        case "Highest priority": return 0
        case "High priority": return 1
        case "Medium priority": return 2
        case "Normal priority": return 3
        case "Low priority": return 4
        case "Lowest priority": return 5
        default: return 6
        }
    }
}

// MARK: - Shared helpers

private enum PriorityRank {
    // Obsidian Tasks orders the default "None" priority BETWEEN Medium and Low, not at the bottom.
    static func of(_ p: TaskPriority?) -> Int {
        switch p {
        case .highest: return 5
        case .high: return 4
        case .medium: return 3
        case nil: return 2
        case .low: return 1
        case .lowest: return 0
        }
    }
}

private enum QueryDate {
    enum Comparison: Sendable {
        case before, after, on
        func matches(_ value: Date?, _ target: Date) -> Bool {
            guard let value else { return false }
            switch self {
            case .before: return value < target
            case .after: return value > target
            case .on: return value == target
            }
        }
    }

    enum Spec: Sendable {
        case absolute(Date)
        case offset(Int)
        func date(reference: Date) -> Date {
            switch self {
            case .absolute(let d): return d
            case .offset(let n): return utc.date(byAdding: .day, value: n, to: reference) ?? reference
            }
        }
    }

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "EEEE"
        return f
    }()

    /// The task parser stores dates at UTC midnight; map "today" to the local calendar day expressed
    /// at UTC midnight so relative comparisons line up with those stored values.
    static func dayStart(_ date: Date) -> Date {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return utc.date(from: comps) ?? date
    }

    static func spec(_ token: String) -> Spec? {
        switch token.trimmingCharacters(in: .whitespaces).lowercased() {
        case "today": return .offset(0)
        case "tomorrow": return .offset(1)
        case "yesterday": return .offset(-1)
        case let iso:
            guard let d = isoFormatter.date(from: iso) else { return nil }
            return .absolute(d)
        }
    }

    static func iso(_ date: Date) -> String { isoFormatter.string(from: date) }
    static func weekday(_ date: Date?) -> String? { date.map { weekdayFormatter.string(from: $0) } }

    static func compareOptional(_ lhs: Date?, _ rhs: Date?) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case (let l?, let r?): return l == r ? .orderedSame : (l < r ? .orderedAscending : .orderedDescending)
        }
    }

    static func compareOptionalStrings(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case (let l?, let r?): return l.localizedCaseInsensitiveCompare(r)
        }
    }
}

private func isPresentationLine(_ line: String) -> Bool {
    let lower = line.lowercased()
    if lower == "short mode" || lower == "full mode" || lower == "explain" || lower == "hide edit button" { return true }
    return lower.hasPrefix("hide ") || lower.hasPrefix("show ")
}

private func parseLimit(_ line: String) -> Int? {
    let lower = line.lowercased()
    for prefix in ["limit to ", "limit "] where lower.hasPrefix(prefix) {
        let rest = String(lower.dropFirst(prefix.count))
            .replacingOccurrences(of: "tasks", with: "")
            .replacingOccurrences(of: "task", with: "")
            .trimmingCharacters(in: .whitespaces)
        if let n = Int(rest) { return n }
    }
    return nil
}
