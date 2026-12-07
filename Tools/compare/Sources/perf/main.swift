import Foundation
import VaultKit
// Usage: perf <vault> <note> — times scanning, engine start, task loading and each query.
func ms(_ start: Date) -> String { String(format: "%.0f ms", Date().timeIntervalSince(start) * 1000) }
let root = URL(fileURLWithPath: CommandLine.arguments[1])
var t = Date(); let all = VaultScanner.scan(root: root); print("scan \(all.count) tasks:", ms(t))
t = Date(); let engine = try! TasksPluginEngine(); engine.enableJavaScript = true; print("engine start:", ms(t))
let content = try! String(contentsOf: root.appendingPathComponent(CommandLine.arguments[2]), encoding: .utf8)
t = Date(); _ = try! engine.run(query: "limit 1", queryFilePath: "x.md", allTasks: all); print("load tasks + trivial query:", ms(t))
let blocks = content.components(separatedBy: "```tasks\n").dropFirst().map { $0.components(separatedBy: "```")[0] }
for (i, q) in blocks.enumerated() {
    t = Date(); let r = try! engine.run(query: q, queryFilePath: "Dashboard.md", allTasks: all)
    print("query \(i + 1) (\(r.taskCount) results):", ms(t))
}
t = Date(); _ = TaskListBuilder.build(content: content, filePath: "Dashboard.md", allTasks: all, onlyHeading: nil); print("whole note, Swift engine:", ms(t))
