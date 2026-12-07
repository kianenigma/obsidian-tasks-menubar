import Foundation
import VaultKit

/// macOS view model: a thin `ObservableObject` over the shared `PresetStore` (tabs + vault) and
/// `TaskListBuilder` (rendering). All tab logic lives in VaultKit (unit-tested); this layer
/// only republishes state to SwiftUI and drives vault scanning.
@MainActor
final class MenuBarModel: ObservableObject {
    private let store: PresetStore

    @Published private(set) var presets: [Preset]
    @Published private(set) var activePresetID: UUID
    @Published private(set) var vaultPath: String
    @Published private(set) var windowSize: WindowSizePreset
    @Published private(set) var allowJavaScriptQueries: Bool

    @Published private(set) var renderItems: [TaskListItem] = []
    @Published private(set) var allFiles: [String] = []
    @Published private(set) var taskCount = 0
    @Published private(set) var isScanning = false
    @Published private(set) var status: String?
    @Published private(set) var validation: VaultValidationResult?

    private var vaultIndex = VaultIndex()
    /// Runs the Tasks plugin's query engine off the main thread.
    private let runner = TasksQueryRunner()
    /// Bumped on every rebuild so a slow, stale build never overwrites a newer one.
    private var buildGeneration = 0

    /// Isolated preferences used by `just run-sample`, so dev runs never touch real config.
    static let devSuite = "io.github.kianenigma.obsidian-tasks-menubar.dev"
    /// Preferences domain of the app before it was renamed from "Obsidian Sidecar".
    static let legacyDomain = "io.parity.obsidian-sidecar.menubar"

    init() {
        // Local dev: `MENUBAR_DEV_VAULT=<path>` (see `just run-sample`) runs against an isolated
        // preferences suite and points at that vault on first launch — never touching the real
        // config, so normal launches always restore whatever was last there.
        let devVault = ProcessInfo.processInfo.environment["MENUBAR_DEV_VAULT"].flatMap {
            $0.isEmpty ? nil : $0
        }
        let defaults = devVault != nil
            ? (UserDefaults(suiteName: Self.devSuite) ?? .standard)
            : .standard
        // Carry settings over from the app's pre-rename bundle ID (one-time, never overwrites).
        if devVault == nil, let legacy = UserDefaults(suiteName: Self.legacyDomain) {
            PresetStore.migrate(from: legacy, to: defaults)
        }

        store = PresetStore(defaults: defaults)
        if let devVault, store.vaultPath.isEmpty {
            store.setVault(devVault)
        }
        presets = store.presets
        activePresetID = store.activePresetID
        vaultPath = store.vaultPath
        windowSize = store.windowSize
        allowJavaScriptQueries = store.allowJavaScriptQueries
        Task { await rescan() }
    }

    func setWindowSize(_ size: WindowSizePreset) {
        store.setWindowSize(size)
        sync()
    }

    func setAllowJavaScriptQueries(_ allowed: Bool) {
        store.setAllowJavaScriptQueries(allowed)
        sync()
        rebuild()
    }

    var activePreset: Preset { store.activePreset }
    var vaultName: String { (vaultPath as NSString).lastPathComponent }

    func obsidianURL(forFile path: String) -> URL {
        ObsidianURL.open(vaultName: vaultName, file: path)
    }

    // MARK: - Vault scanning

    func rescan() async {
        guard !vaultPath.isEmpty else {
            validation = nil
            vaultIndex = VaultIndex()
            allFiles = []
            renderItems = []
            taskCount = 0
            status = "Choose your Obsidian vault folder in Settings."
            return
        }
        isScanning = true
        let root = URL(fileURLWithPath: vaultPath)
        validation = VaultValidator.validate(folder: root)
        let index = await Task.detached(priority: .userInitiated) {
            VaultScanner.index(root: root)
        }.value
        allFiles = index.files
        vaultIndex = index
        isScanning = false
        rebuild()
    }

    func refresh() {
        Task { await rescan() }
    }

    // MARK: - Tab selection & CRUD

    func selectPreset(_ id: UUID) {
        store.setActive(id)
        sync()
        rebuild()
    }

    @discardableResult
    func addPreset() -> Preset {
        let preset = store.addPreset(name: "New Tab", file: activePreset.file, heading: "")
        sync()
        rebuild()
        return preset
    }

    func renamePreset(_ id: UUID, to name: String) {
        store.rename(id, to: name)
        sync()
    }

    func updatePreset(_ id: UUID, file: String, heading: String) {
        store.update(id, file: file, heading: heading)
        sync()
        if id == activePresetID { rebuild() }
    }

    func moveUp(_ id: UUID) { store.moveUp(id); sync() }
    func moveDown(_ id: UUID) { store.moveDown(id); sync() }

    func deletePreset(_ id: UUID) {
        store.delete(id)
        sync()
        rebuild()
    }

    // MARK: - Vault & import/export

    func setVault(_ url: URL) {
        store.setVault(url.path)
        sync()
        Task { await rescan() }
    }

    func exportData() throws -> Data { try store.exportData() }

    func importData(_ data: Data) throws {
        try store.importData(data)
        sync()
        rebuild()
    }

    // MARK: - Internals

    private func sync() {
        presets = store.presets
        activePresetID = store.activePresetID
        vaultPath = store.vaultPath
        windowSize = store.windowSize
        allowJavaScriptQueries = store.allowJavaScriptQueries
    }

    private func rebuild() {
        buildGeneration += 1
        let generation = buildGeneration
        guard !vaultPath.isEmpty else { return }
        let preset = activePreset
        let fileURL = URL(fileURLWithPath: vaultPath).appendingPathComponent(preset.file)
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            isScanning = false
            renderItems = []
            taskCount = 0
            status = "Couldn't open \(preset.file) — pick a file in settings."
            return
        }
        let onlyHeading = preset.heading.isEmpty ? nil : preset.heading
        let vault = vaultIndex
        let allowJavaScript = allowJavaScriptQueries
        isScanning = true
        Task {
            let result = await runner.build(
                content: content,
                filePath: preset.file,
                vault: vault,
                onlyHeading: onlyHeading,
                allowJavaScript: allowJavaScript
            )
            guard generation == buildGeneration else { return }
            isScanning = false
            renderItems = result.items
            taskCount = result.count
            status = result.items.isEmpty ? "Nothing to show for this file/heading yet." : nil
        }
    }
}
