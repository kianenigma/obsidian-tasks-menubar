import Foundation
import VaultKit

// Usage: vaultkit-dump <vault-folder> <note.md>[::<heading>] ...
//
// Prints what the menu-bar app would list for each note (optionally limited to one heading),
// using the same VaultKit calls as the app. With COMPACT=1 it prints only `## headings`, group
// names and `[status] description` lines, the format compare.sh diffs against the Tasks plugin.

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write(Data("usage: vaultkit-dump <vault-folder> <note.md>[::<heading>] ...\n".utf8))
    exit(2)
}
let root = URL(fileURLWithPath: args[1])
let compact = ProcessInfo.processInfo.environment["COMPACT"] != nil
let allTasks = VaultScanner.scan(root: root)
// ENGINE=swift uses the built-in Swift engine; default is the Tasks plugin's own (JavaScriptCore).
let pluginEngine: TasksPluginEngine? = ProcessInfo.processInfo.environment["ENGINE"] == "swift" ? nil : try! TasksPluginEngine()
// ENABLE_JS=1 allows `… by function` queries (match it to the Tasks setting in Obsidian).
pluginEngine?.enableJavaScript = ProcessInfo.processInfo.environment["ENABLE_JS"] != nil

func describe(_ task: TaskItem) -> String {
    var line = "[\(task.statusSymbol)] \(task.description)"
    guard !compact else { return line }
    if let priority = task.priority { line += " \(priority.emoji)" }
    if let due = task.dueDate { line += " 📅 \(due.formatted(.iso8601.year().month().day()))" }
    if !task.tags.isEmpty { line += " " + task.tags.map { "#\($0)" }.joined(separator: " ") }
    return line
}

if !compact {
    print("Indexed \(allTasks.count) tasks in \(VaultScanner.markdownFiles(root: root).count) files")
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
    let result = TaskListBuilder.build(content: content, filePath: file, allTasks: allTasks, onlyHeading: heading, pluginEngine: pluginEngine)
    if !compact {
        print("\n=== \(file)\(heading.map { " › \($0)" } ?? "") — \(result.count) tasks")
    }
    for item in result.items {
        switch item {
        case .heading(let text, let level):
            if !compact || level == 2 { print(String(repeating: "#", count: level) + " " + text) }
        case .literalTask(let task, _):
            print("    " + describe(task))
        case .group(let name, let tasks):
            if !name.isEmpty { print("  [group] \(name)") }
            for indexed in tasks {
                print("    " + describe(indexed.task) + (compact ? "" : "   ← \(indexed.path)"))
            }
        case .emptyBlock:
            print("  (no matching tasks)")
        case .queryError(let message):
            print("  ✖ Query error: \(message)")
        case .unsupported(let lines):
            print("  ⚠ Not applied: \(lines.joined(separator: " · "))")
        }
    }
}
