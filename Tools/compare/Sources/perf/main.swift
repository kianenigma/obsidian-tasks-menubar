import Foundation
import VaultKit
// Usage: perf <vault> <note> — times scanning, engine start, task loading and each query.
func ms(_ start: Date) -> String { String(format: "%.0f ms", Date().timeIntervalSince(start) * 1000) }
let root = URL(fileURLWithPath: CommandLine.arguments[1])
var t = Date(); let vault = VaultScanner.index(root: root); let all = vault.tasks; print("scan \(all.count) tasks:", ms(t))
t = Date(); let engine = try! TasksPluginEngine(); engine.enableJavaScript = true; print("engine start:", ms(t))
let content = try! String(contentsOf: root.appendingPathComponent(CommandLine.arguments[2]), encoding: .utf8)
t = Date(); _ = try! engine.run(query: "limit 1", queryFilePath: "x.md", vault: vault); print("load tasks + trivial query:", ms(t))
let blocks = content.components(separatedBy: "```tasks\n").dropFirst().map { $0.components(separatedBy: "```")[0] }
for (i, q) in blocks.enumerated() {
    t = Date(); let r = try! engine.run(query: q, queryFilePath: "Dashboard.md", vault: vault)
    print("query \(i + 1) (\(r.taskCount) results):", ms(t))
}
t = Date(); _ = TaskListBuilder.build(content: content, filePath: "Dashboard.md", vault: vault, onlyHeading: nil, engine: engine); print("whole note (tasks already loaded):", ms(t))
if let changed = vault.files.first {
    t = Date(); let patched = VaultScanner.apply(changes: [changed], to: vault, root: root); print("patch index for one changed note (\(patched.tasks.count) tasks):", ms(t))
    t = Date(); _ = try! engine.run(query: "limit 1", queryFilePath: "x.md", vault: patched); print("reload engine after the patch:", ms(t))
}
