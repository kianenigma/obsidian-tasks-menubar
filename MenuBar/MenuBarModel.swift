import Foundation
import VaultKit

@MainActor
final class MenuBarModel: ObservableObject {
    enum RenderItem: Identifiable {
        case heading(text: String, level: Int)
        case literalTask(task: TaskItem, path: String)
        case group(name: String, tasks: [IndexedTask])
        case emptyBlock
        case unsupported([String])

        var id: String {
            switch self {
            case .heading(let t, let l): return "h\(l):\(t)"
            case .literalTask(let t, _): return "t:\(t.statusSymbol):\(t.description):\(t.dueDate?.timeIntervalSince1970 ?? -1)"
            case .group(let n, let tasks): return "g:\(n):\(tasks.first?.id ?? "∅"):\(tasks.count)"
            case .emptyBlock: return "empty:\(UUID().uuidString)"
            case .unsupported(let lines): return "u:\(lines.joined(separator: "|"))"
            }
        }
    }

    @Published private(set) var vaultPath: String
    @Published private(set) var selectedFile: String
    @Published private(set) var heading: String

    @Published private(set) var renderItems: [RenderItem] = []
    @Published private(set) var allFiles: [String] = []
    @Published private(set) var taskCount = 0
    @Published private(set) var isScanning = false
    @Published private(set) var status: String?
    @Published private(set) var validation: VaultValidationResult?

    private var allTasks: [IndexedTask] = []

    private enum Key {
        static let vault = "vaultPath"
        static let file = "selectedFile"
        static let heading = "selectedHeading"
    }

    init() {
        let defaults = UserDefaults.standard
        vaultPath = defaults.string(forKey: Key.vault) ?? ""
        selectedFile = defaults.string(forKey: Key.file) ?? "Dashboard.md"
        heading = defaults.string(forKey: Key.heading) ?? ""
        Task { await rescan() }
    }

    func rescan() async {
        guard !vaultPath.isEmpty else {
            validation = nil
            allTasks = []
            allFiles = []
            renderItems = []
            taskCount = 0
            status = "Choose your Obsidian vault folder in Settings."
            return
        }
        isScanning = true
        let root = URL(fileURLWithPath: vaultPath)
        validation = VaultValidator.validate(folder: root)
        let scanned = await Task.detached(priority: .userInitiated) {
            (files: VaultScanner.markdownFiles(root: root), tasks: VaultScanner.scan(root: root))
        }.value
        allFiles = scanned.files
        allTasks = scanned.tasks
        isScanning = false
        rebuild()
    }

    func selectFile(_ file: String) {
        selectedFile = file
        persist()
        rebuild()
    }

    func applyHeading(_ value: String) {
        heading = value.trimmingCharacters(in: .whitespaces)
        persist()
        rebuild()
    }

    func setVault(_ url: URL) {
        vaultPath = url.path
        persist()
        Task { await rescan() }
    }

    func refresh() {
        Task { await rescan() }
    }

    var vaultName: String { (vaultPath as NSString).lastPathComponent }

    func obsidianURL(forFile path: String) -> URL {
        ObsidianURL.open(vaultName: vaultName, file: path)
    }

    private func rebuild() {
        let fileURL = URL(fileURLWithPath: vaultPath).appendingPathComponent(selectedFile)
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            renderItems = []
            taskCount = 0
            status = "Couldn't open \(selectedFile) — pick a file in settings."
            return
        }
        let onlyHeading = heading.isEmpty ? nil : heading
        let result = Self.render(content: content, filePath: selectedFile, allTasks: allTasks, onlyHeading: onlyHeading)
        renderItems = result.items
        taskCount = result.count
        status = result.items.isEmpty ? "Nothing to show for this file/heading yet." : nil
    }

    private static func render(
        content: String,
        filePath: String,
        allTasks: [IndexedTask],
        onlyHeading: String?
    ) -> (items: [RenderItem], count: Int) {
        let doc = MarkdownDocument(content: content)
        let headings = doc.headings()
        let literalByHeading = Dictionary(
            grouping: doc.indexedTasks().filter { $0.task.isActionable },
            by: { $0.heading }
        )
        let queriesByHeading = Dictionary(grouping: doc.taskQueryBlocks(), by: { $0.heading })

        var sectionOrder: [String?] = [nil]
        for h in headings where !sectionOrder.contains(h.text) { sectionOrder.append(h.text) }

        var items: [RenderItem] = []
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

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(vaultPath, forKey: Key.vault)
        defaults.set(selectedFile, forKey: Key.file)
        defaults.set(heading, forKey: Key.heading)
    }
}
