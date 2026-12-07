import Foundation
import VaultKit

// Usage: vaultkit-dump <vault-folder> <note.md>[::<heading>] ...
//
// Prints what the menu-bar app would list for each note (optionally limited to one heading),
// using the same VaultKit calls as the app. With COMPACT=1 it prints only `## headings`, group
// names and `[status] description` lines, the format compare.sh diffs against the Tasks plugin.
// TODAY=YYYY-MM-DD pins the date relative queries (`due today`, `next week`) are resolved against.

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write(Data("usage: vaultkit-dump <vault-folder> <note.md>[::<heading>] ...\n".utf8))
    exit(2)
}
let root = URL(fileURLWithPath: args[1])
let compact = ProcessInfo.processInfo.environment["COMPACT"] != nil
let vault = VaultScanner.index(root: root)
let allTasks = vault.tasks
let engine = try! TasksPluginEngine()
// ENABLE_JS=1 allows `… by function` queries (match it to the Tasks setting in Obsidian).
engine.enableJavaScript = ProcessInfo.processInfo.environment["ENABLE_JS"] != nil
if let today = ProcessInfo.processInfo.environment["TODAY"], !today.isEmpty {
    // Local noon, like the pinned clock in obsidian-dump.js, so time zones can't shift the day.
    let parts = today.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3,
          let noon = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else {
        FileHandle.standardError.write(Data("TODAY must be YYYY-MM-DD, got \(today)\n".utf8))
        exit(2)
    }
    try! engine.pinClock(to: noon)
}

func describe(_ task: TaskItem) -> String {
    var line = "[\(task.statusSymbol)] \(task.description)"
    guard !compact else { return line }
    if let priority = task.priority { line += " \(priority.emoji)" }
    if let due = task.dueDate { line += " 📅 \(due.formatted(.iso8601.year().month().day()))" }
    if !task.tags.isEmpty { line += " " + task.tags.map { "#\($0)" }.joined(separator: " ") }
    return line
}

if !compact {
    print("Indexed \(allTasks.count) tasks in \(vault.files.count) files")
    print("Vault check: \(VaultValidator.validate(folder: root))")
}

for spec in args.dropFirst(2) {
    let parts = spec.components(separatedBy: "::")
    let file = parts[0]
    let heading = parts.count > 1 ? parts[1] : nil
    guard let content = try? String(contentsOf: root.appendingPathComponent(file), encoding: .utf8) else {
        print("!! cannot read \(file)")
        continue
    }
    let result = TaskListBuilder.build(content: content, filePath: file, vault: vault, onlyHeading: heading, engine: engine)
    if !compact {
        print("\n=== \(file)\(heading.map { " › \($0)" } ?? "") — \(result.count) tasks")
    }
    for item in result.items {
        switch item {
        case .heading(let text, let level):
            if !compact || level == 2 { print(String(repeating: "#", count: level) + " " + text) }
        case .literalTask(let task):
            print("    " + describe(task.task))
        case .group(let name, let tasks):
            if !name.isEmpty { print("  [group] \(name)") }
            for indexed in tasks {
                print("    " + describe(indexed.task) + (compact ? "" : "   ← \(indexed.path)"))
            }
        case .emptyBlock:
            print("  (no matching tasks)")
        case .headingNotFound(let heading, _):
            print("  (no heading \(heading))")
        case .queryError(let message):
            if compact {
                // Same shape as obsidian-dump.js: whitespace collapsed, first 400 characters.
                let flat = message.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                print("  [error] \(flat.prefix(400))")
            } else {
                print("  ✖ Query error: \(message)")
            }
        }
    }
}
