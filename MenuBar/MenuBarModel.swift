import AppKit
import VaultKit

/// macOS view model: a thin `ObservableObject` over the shared `PresetStore` (tabs + vault) and
/// `TaskListBuilder` (rendering). All tab logic lives in VaultKit (unit-tested); this layer
/// only republishes state to SwiftUI and drives vault scanning.
@MainActor
final class MenuBarModel: ObservableObject {
    private let store: PresetStore

    /// The user's tabs, as edited in Settings → Tabs.
    @Published private(set) var presets: [Preset]
    /// The tabs the panel shows: `presets`, plus the automatic due tab when it's on.
    @Published private(set) var tabs: [Preset]
    @Published private(set) var activePresetID: UUID
    @Published private(set) var vaultPath: String
    @Published private(set) var windowSize: WindowSizePreset
    @Published private(set) var allowJavaScriptQueries: Bool
    @Published private(set) var showsDueCountInMenuBar: Bool
    @Published private(set) var showsDueTab: Bool
    @Published private(set) var dueTabPosition: DueTabPosition
    @Published private(set) var hasSeenOnboarding: Bool
    /// Open tasks in the vault that are overdue or due today (the menu-bar count).
    @Published private(set) var dueCount = 0
    /// The moment rows' relative dates ("Today", "2 days overdue") are worked out from. Moves
    /// forward when the day changes, so the panel and the count update at midnight.
    @Published private(set) var now = Date()

    @Published private(set) var renderItems: [TaskListItem] = []
    @Published private(set) var allFiles: [String] = []
    @Published private(set) var taskCount = 0
    @Published private(set) var isScanning = false
    @Published private(set) var status: String?
    @Published private(set) var validation: VaultValidationResult?
    /// When the vault index was last brought up to date (full scan or a change from the watcher).
    @Published private(set) var lastRefresh: Date?
    /// True while the vault folder is watched for changes.
    @Published private(set) var isWatching = false
    /// False when the vault folder isn't inside any vault Obsidian knows, so clicking a task can't
    /// open it there. Nil until checked.
    @Published private(set) var isKnownToObsidian: Bool?

    /// A newer release than this app, found by the daily update check. Nil when there's none,
    /// or the check is off.
    @Published private(set) var availableUpdate: ReleaseInfo?
    @Published private(set) var checksForUpdates: Bool
    @Published private(set) var lastUpdateCheck: Date?
    @Published private(set) var updateCheckError: String?
    @Published private(set) var isCheckingForUpdates = false

    private var vaultIndex = VaultIndex()
    /// Asks GitHub for the latest release: the app's only network request.
    private let updates: UpdateChecker
    /// The update check in progress, so two never run at once.
    private var updateCheck: Task<Void, Never>?
    /// Runs the Tasks plugin's query engine off the main thread.
    private let runner = TasksQueryRunner()
    /// Bumped on every rebuild so a slow, stale build never overwrites a newer one.
    private var buildGeneration = 0

    /// Reports notes that change on disk, so edits made in Obsidian show up without Refresh.
    private var watcher: VaultWatcher?
    /// Scans and patches of `vaultIndex` run one at a time, in order, so none is lost.
    private var indexWork: Task<Void, Never>?
    private var panelIsOpen = false
    /// The index changed while the panel was closed; rebuild the list when it opens.
    private var needsRebuild = false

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
        tabs = store.tabs
        activePresetID = store.activePresetID
        vaultPath = store.vaultPath
        windowSize = store.windowSize
        allowJavaScriptQueries = store.allowJavaScriptQueries
        showsDueCountInMenuBar = store.showsDueCountInMenuBar
        showsDueTab = store.showsDueTab
        dueTabPosition = store.dueTabPosition
        hasSeenOnboarding = store.hasSeenOnboarding
        updates = UpdateChecker(
            currentVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            defaults: defaults
        )
        checksForUpdates = updates.isEnabled
        syncUpdates()
        watchForDayChanges()
        Task { await rescan() }
        checkForUpdatesIfDue()
    }

    // MARK: - Update check

    /// The running app's version, e.g. "0.1.0".
    var appVersion: String { updates.currentVersion?.description ?? "unknown" }

    func setChecksForUpdates(_ checks: Bool) {
        updates.setEnabled(checks)
        checksForUpdates = checks
        syncUpdates()
        if checks { checkForUpdatesIfDue() }
    }

    /// On launch and when the panel opens; asks GitHub only when the last check was a day ago.
    private func checkForUpdatesIfDue() {
        guard updates.isDue() else { return }
        checkForUpdates()
    }

    /// Settings → Check Now: asks GitHub whenever the last check was.
    func checkForUpdates() {
        guard updates.isEnabled, updateCheck == nil else { return }
        isCheckingForUpdates = true
        updateCheck = Task {
            await updates.check()
            updateCheck = nil
            syncUpdates()
        }
    }

    private func syncUpdates() {
        availableUpdate = updates.availableUpdate
        lastUpdateCheck = updates.lastCheck
        updateCheckError = updates.lastError
        isCheckingForUpdates = updateCheck != nil
    }

    func setShowsDueCountInMenuBar(_ shows: Bool) {
        store.setShowsDueCountInMenuBar(shows)
        syncAndRebuildIfTabChanged()
    }

    func setShowsDueTab(_ shows: Bool) {
        store.setShowsDueTab(shows)
        syncAndRebuildIfTabChanged()
    }

    func setDueTabPosition(_ position: DueTabPosition) {
        store.setDueTabPosition(position)
        sync()
    }

    /// Hiding the due tab while it's selected selects another tab, which needs its list built.
    private func syncAndRebuildIfTabChanged() {
        let before = activePresetID
        sync()
        if activePresetID != before { rebuild() }
    }

    // MARK: - Welcome guide

    func markOnboardingSeen() {
        store.markOnboardingSeen()
        sync()
    }

    /// Notes the welcome guide offers as tabs: dashboards first, then notes with the most open tasks.
    func suggestedNotes(limit: Int = 5) -> [NoteSuggestion] {
        vaultIndex.suggestedNotes(limit: limit)
    }

    /// Open tasks anywhere in the vault.
    var openTaskCount: Int {
        vaultIndex.tasks.reduce(0) { $0 + ($1.task.isActionable ? 1 : 0) }
    }

    /// The headings of a note (vault-relative `path`), in order, for picking one section of it.
    func headings(inNote path: String) -> [String] {
        let url = URL(fileURLWithPath: vaultPath).appendingPathComponent(path)
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return MarkdownDocument(content: content).headings().map(\.text)
    }

    /// Adds a tab showing a note (or one heading of it) and makes it the active tab.
    @discardableResult
    func addNoteTab(file: String, heading: String) -> Preset {
        let preset = store.addPreset(name: Preset.defaultName(file: file, heading: heading), file: file, heading: heading)
        sync()
        rebuild()
        return preset
    }

    // MARK: - The day changing

    /// macOS posts `NSCalendarDayChanged` at midnight (and on waking up in a new day); waking from
    /// sleep and time-zone changes are checked too, in case a day went by unnoticed.
    private func watchForDayChanges() {
        let center = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkForNewDay() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForNewDay() }
        }
    }

    private func checkForNewDay() {
        let current = Date()
        guard !Calendar.current.isDate(current, inSameDayAs: now) else { return }
        now = current
        updateDueCount()
        // Queries with relative dates ("due today", "due before tomorrow") match different tasks now.
        if panelIsOpen { rebuild() } else { needsRebuild = true }
    }

    private func updateDueCount() {
        dueCount = vaultIndex.overdueOrDueTodayCount(now: now)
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

    /// The `obsidian://` link that opens a note (vault-relative `path`) in Obsidian, or nil when
    /// Obsidian has no vault containing it. The vault is looked up in Obsidian's own list rather
    /// than guessed from the folder's name, which fails when the chosen folder is a subfolder of a
    /// vault or a folder Obsidian never opened.
    func obsidianURL(forFile path: String) -> URL? {
        let note = URL(fileURLWithPath: vaultPath).appendingPathComponent(path)
        let match = ObsidianVaults.locate(note, in: ObsidianVaults.load())
        isKnownToObsidian = match != nil
        return match.map { ObsidianURL.open(vault: $0.vault, file: $0.path) }
    }

    /// Opens a note (vault-relative `path`) in Obsidian, or explains why it can't.
    func openInObsidian(_ path: String) {
        if let url = obsidianURL(forFile: path) {
            NSWorkspace.shared.open(url)
        } else {
            NotInObsidianAlert.show(vaultPath: vaultPath, note: path)
        }
    }

    func showInFinder(_ path: String) {
        let note = URL(fileURLWithPath: vaultPath).appendingPathComponent(path)
        NSWorkspace.shared.activateFileViewerSelecting([note])
    }

    // MARK: - Vault scanning

    /// Full rescan of the vault (launch, vault change, the Refresh button).
    func rescan() async {
        await serially { await self.fullScan() }.value
    }

    func refresh() {
        Task { await rescan() }
    }

    /// The menu-bar panel was opened or closed. Changes that arrived while it was closed are
    /// applied to the list when it opens.
    func panelVisibilityChanged(isOpen: Bool) {
        panelIsOpen = isOpen
        if isOpen {
            checkForNewDay()
            checkForUpdatesIfDue()
        }
        if isOpen, needsRebuild {
            rebuild()
        }
    }

    private func fullScan() async {
        guard !vaultPath.isEmpty else {
            stopWatching()
            validation = nil
            vaultIndex = VaultIndex()
            updateDueCount()
            allFiles = []
            renderItems = []
            taskCount = 0
            lastRefresh = nil
            status = "Choose your Obsidian vault folder in Settings."
            return
        }
        isScanning = true
        let root = URL(fileURLWithPath: vaultPath)
        validation = VaultValidator.validate(folder: root)
        isKnownToObsidian = ObsidianVaults.locate(root, in: ObsidianVaults.load()) != nil
        // Watch first, so a note saved during the scan still gets reported afterwards.
        startWatching(root)
        let index = await Task.detached(priority: .userInitiated) {
            VaultScanner.index(root: root)
        }.value
        guard root.path == vaultPath else { return }   // the vault changed meanwhile
        allFiles = index.files
        vaultIndex = index
        updateDueCount()
        lastRefresh = Date()
        isScanning = false
        rebuild()
    }

    private func startWatching(_ root: URL) {
        if watcher?.root == root { return }
        stopWatching()
        let watcher = VaultWatcher(root: root) { [weak self] change in
            Task { @MainActor in self?.vaultChanged(change, root: root) }
        }
        isWatching = watcher.start()
        self.watcher = isWatching ? watcher : nil
    }

    private func stopWatching() {
        watcher?.stop()
        watcher = nil
        isWatching = false
    }

    private func vaultChanged(_ change: VaultWatcher.Change, root: URL) {
        guard root.path == vaultPath else { return }
        switch change {
        case .rescan:
            refresh()
        case .paths(let paths):
            serially { await self.patch(paths, root: root) }
        }
    }

    /// Re-reads only the notes that changed and updates the index in place.
    private func patch(_ paths: Set<String>, root: URL) async {
        guard root.path == vaultPath else { return }
        let before = vaultIndex
        let after = await Task.detached(priority: .userInitiated) {
            VaultScanner.apply(changes: paths, to: before, root: root)
        }.value
        guard root.path == vaultPath else { return }
        lastRefresh = Date()
        guard after != before || activePresetReads(paths) else { return }
        vaultIndex = after
        updateDueCount()
        allFiles = after.files
        if panelIsOpen {
            rebuild()
        } else {
            // Rebuilding reloads every task into the engine; wait until someone looks.
            needsRebuild = true
        }
    }

    /// A note tab re-reads its note on every build, so an edit there matters even when it
    /// changes no task (e.g. a query block's text).
    private func activePresetReads(_ paths: Set<String>) -> Bool {
        let preset = activePreset
        return preset.kind == .note && paths.contains(preset.file)
    }

    @discardableResult
    private func serially(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = indexWork
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        indexWork = task
        return task
    }

    // MARK: - Tab selection & CRUD

    func selectPreset(_ id: UUID) {
        store.setActive(id)
        sync()
        rebuild()
    }

    /// Adds a tab of the same kind as the active one, pointing at the same note or query.
    @discardableResult
    func addPreset() -> Preset {
        let current = activePreset
        let preset = store.addPreset(Preset(
            name: "New Tab", kind: current.kind, file: current.file, heading: "", query: current.query
        ))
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

    func setKind(_ id: UUID, to kind: Preset.Kind) {
        store.setKind(id, to: kind)
        sync()
        if id == activePresetID { rebuild() }
    }

    func updateQuery(_ id: UUID, query: String) {
        store.update(id, query: query)
        sync()
        if id == activePresetID { rebuild() }
    }

    /// Runs a query tab's query for its editor: the plugin's error, or how many tasks match.
    func checkQuery(_ query: String) async -> QueryCheck {
        await runner.check(query: query, vault: vaultIndex, allowJavaScript: allowJavaScriptQueries)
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
        tabs = store.tabs
        activePresetID = store.activePresetID
        vaultPath = store.vaultPath
        windowSize = store.windowSize
        allowJavaScriptQueries = store.allowJavaScriptQueries
        showsDueCountInMenuBar = store.showsDueCountInMenuBar
        showsDueTab = store.showsDueTab
        dueTabPosition = store.dueTabPosition
        hasSeenOnboarding = store.hasSeenOnboarding
    }

    private func rebuild() {
        needsRebuild = false
        buildGeneration += 1
        let generation = buildGeneration
        guard !vaultPath.isEmpty else { return }
        let preset = activePreset
        var content: String?
        if preset.kind == .note, !preset.isDueTab {
            let fileURL = URL(fileURLWithPath: vaultPath).appendingPathComponent(preset.file)
            content = try? String(contentsOf: fileURL, encoding: .utf8)
            guard content != nil else {
                isScanning = false
                renderItems = []
                taskCount = 0
                status = preset.file.isEmpty
                    ? "Pick a note for this tab in Settings → Tabs."
                    : "Couldn't open \(preset.file) — pick a note in Settings → Tabs."
                return
            }
        }
        let vault = vaultIndex
        let allowJavaScript = allowJavaScriptQueries
        isScanning = true
        Task {
            let result = await runner.build(
                preset: preset,
                noteContent: content,
                vault: vault,
                allowJavaScript: allowJavaScript
            )
            guard generation == buildGeneration else { return }
            isScanning = false
            renderItems = result.items
            taskCount = result.count
            status = Self.emptyStatus(for: preset, items: result.items)
        }
    }

    /// What the panel says instead of a list when a tab has nothing to show.
    private static func emptyStatus(for preset: Preset, items: [TaskListItem]) -> String? {
        if case .headingNotFound(let heading, let file)? = items.first {
            return "There's no heading “\(heading)” in \(file). It may have been renamed. Pick another in Settings → Tabs."
        }
        guard items.isEmpty else { return nil }
        if preset.isDueTab {
            return "Nothing overdue or due today."
        }
        if preset.kind == .note, !preset.heading.isEmpty {
            return "No open tasks under “\(preset.heading)” in \(preset.file)."
        }
        return "No open tasks in \(preset.file)."
    }
}
