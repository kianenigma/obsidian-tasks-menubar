import Foundation

/// Persistent home for the menu-bar app's tabs. Owns the ordered `[Preset]`, the active tab,
/// and the single global vault path, all backed by `UserDefaults`. Guarantees the list is
/// never empty and the active id always points at a tab in `tabs` (a stored preset, or the
/// automatic due tab while it's shown).
///
/// Plain Foundation (not `@MainActor`, no SwiftUI) so it's unit-testable; `MenuBarModel` wraps it.
public final class PresetStore {
    public private(set) var presets: [Preset]
    public private(set) var activePresetID: UUID
    public private(set) var vaultPath: String
    /// App-wide display size — a chrome preference, not vault config, so it survives vault changes.
    public private(set) var windowSize: WindowSizePreset
    /// Let query blocks run `filter/sort/group by function` (JavaScript written in notes). Off by
    /// default, like the Tasks plugin. A per-machine setting: not exported with tabs.
    public private(set) var allowJavaScriptQueries: Bool
    /// Show the number of overdue and due-today tasks next to the menu-bar icon. Off by default.
    public private(set) var showsDueCountInMenuBar: Bool
    /// With the menu-bar count on, also show the automatic tab listing the tasks it counts
    /// (`Preset.dueTab`). On by default.
    public private(set) var showsDueTab: Bool
    /// Whether the due tab comes before or after the stored tabs.
    public private(set) var dueTabPosition: DueTabPosition
    /// The welcome guide has been shown (and closed) once. It isn't shown again by itself.
    public private(set) var hasSeenOnboarding: Bool

    private let defaults: UserDefaults

    private enum Key {
        static let presets = "presets.v1"
        static let active = "activePresetID"
        static let vault = "vaultPath"
        static let windowSize = "windowSize"
        static let allowJavaScript = "allowJavaScriptQueries"
        static let dueCount = "showsDueCountInMenuBar"
        static let dueTab = "showsDueTab"
        static let dueTabPosition = "dueTabPosition"
        static let onboarding = "hasSeenOnboarding"
        // Legacy single-config keys, migrated once on first launch.
        static let legacyFile = "selectedFile"
        static let legacyHeading = "selectedHeading"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.vaultPath = defaults.string(forKey: Key.vault) ?? ""
        self.windowSize = defaults.string(forKey: Key.windowSize)
            .flatMap(WindowSizePreset.init(rawValue:)) ?? .compact
        self.allowJavaScriptQueries = defaults.bool(forKey: Key.allowJavaScript)
        self.showsDueCountInMenuBar = defaults.bool(forKey: Key.dueCount)
        self.showsDueTab = defaults.object(forKey: Key.dueTab) as? Bool ?? true
        self.dueTabPosition = defaults.string(forKey: Key.dueTabPosition)
            .flatMap(DueTabPosition.init(rawValue:)) ?? .first
        self.hasSeenOnboarding = defaults.bool(forKey: Key.onboarding)

        let loaded = Self.loadPresets(from: defaults)
        self.presets = loaded

        self.activePresetID = defaults.string(forKey: Key.active).flatMap(UUID.init(uuidString:)) ?? loaded[0].id
        keepActiveTabVisible()

        persist()
    }

    /// The tabs the panel shows, in order: the stored presets, plus the automatic due tab when
    /// the menu-bar count and the tab are both on.
    public var tabs: [Preset] {
        guard showsDueCountInMenuBar, showsDueTab else { return presets }
        switch dueTabPosition {
        case .first: return [Preset.dueTab] + presets
        case .last: return presets + [Preset.dueTab]
        }
    }

    public var activePreset: Preset {
        tabs.first { $0.id == activePresetID } ?? presets[0]
    }

    // MARK: - Mutations

    @discardableResult
    public func addPreset(name: String, file: String, heading: String) -> Preset {
        addPreset(Preset(name: name, file: file, heading: heading))
    }

    /// Appends a tab and makes it the active one.
    @discardableResult
    public func addPreset(_ preset: Preset) -> Preset {
        presets.append(preset)
        activePresetID = preset.id
        persist()
        return preset
    }

    public func rename(_ id: UUID, to name: String) {
        mutate(id) { $0.name = name }
    }

    public func update(_ id: UUID, file: String, heading: String) {
        mutate(id) {
            $0.file = file
            $0.heading = heading
        }
    }

    /// Switches a tab between showing a note and running a query. The other kind's settings are
    /// kept, so switching back restores them.
    public func setKind(_ id: UUID, to kind: Preset.Kind) {
        mutate(id) { $0.kind = kind }
    }

    public func update(_ id: UUID, query: String) {
        mutate(id) { $0.query = query }
    }

    public func moveUp(_ id: UUID) {
        guard let i = presets.firstIndex(where: { $0.id == id }), i > 0 else { return }
        presets.swapAt(i, i - 1)
        persist()
    }

    public func moveDown(_ id: UUID) {
        guard let i = presets.firstIndex(where: { $0.id == id }), i < presets.count - 1 else { return }
        presets.swapAt(i, i + 1)
        persist()
    }

    public func delete(_ id: UUID) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        presets.remove(at: i)
        if presets.isEmpty {
            presets = Preset.starterTabs()
        }
        if !tabs.contains(where: { $0.id == activePresetID }) {
            // Focus the survivor nearest the removed slot.
            activePresetID = presets[min(i, presets.count - 1)].id
        }
        persist()
    }

    public func setWindowSize(_ size: WindowSizePreset) {
        windowSize = size
        persist()
    }

    public func setAllowJavaScriptQueries(_ allowed: Bool) {
        allowJavaScriptQueries = allowed
        persist()
    }

    public func setShowsDueCountInMenuBar(_ shows: Bool) {
        showsDueCountInMenuBar = shows
        keepActiveTabVisible()
        persist()
    }

    public func setShowsDueTab(_ shows: Bool) {
        showsDueTab = shows
        keepActiveTabVisible()
        persist()
    }

    public func setDueTabPosition(_ position: DueTabPosition) {
        dueTabPosition = position
        persist()
    }

    public func markOnboardingSeen() {
        hasSeenOnboarding = true
        persist()
    }

    public func setActive(_ id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activePresetID = id
        persist()
    }

    /// Selecting a new vault wipes all tabs and settings, leaving the starter tabs.
    /// JavaScript in queries is switched off again: it's a trust decision about that vault's notes.
    public func setVault(_ path: String) {
        vaultPath = path
        allowJavaScriptQueries = false
        presets = Preset.starterTabs()
        activePresetID = presets[0].id
        persist()
    }

    // MARK: - Migration

    /// Every key `PresetStore` persists. Used to carry settings across a bundle-ID change.
    static let persistedKeys = [Key.presets, Key.active, Key.vault, Key.windowSize, Key.allowJavaScript, Key.dueCount, Key.dueTab, Key.dueTabPosition, Key.onboarding, Key.legacyFile, Key.legacyHeading]

    /// One-time copy of settings from an older preferences domain (e.g. a previous bundle ID) into
    /// `target`. Only runs when `target` has never been used, so it can't clobber newer settings.
    /// Returns true when something was copied.
    @discardableResult
    public static func migrate(from source: UserDefaults, to target: UserDefaults) -> Bool {
        let targetUsed = persistedKeys.contains { target.object(forKey: $0) != nil }
        guard !targetUsed else { return false }
        var copied = false
        for key in persistedKeys {
            if let value = source.object(forKey: key) {
                target.set(value, forKey: key)
                copied = true
            }
        }
        return copied
    }

    // MARK: - Import / Export

    /// JSON of the presets only — no vault path — so it moves cleanly between vaults.
    public func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(PresetDocument(presets: presets))
    }

    /// Replace all presets from an exported document. Keeps the current vault; focuses the first tab.
    public func importData(_ data: Data) throws {
        let doc = try JSONDecoder().decode(PresetDocument.self, from: data)
        presets = doc.presets.isEmpty ? Preset.starterTabs() : doc.presets
        activePresetID = presets[0].id
        persist()
    }

    // MARK: - Internals

    private func mutate(_ id: UUID, _ change: (inout Preset) -> Void) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        change(&presets[i])
        persist()
    }

    /// When the active tab is no longer shown (the due tab was hidden), focus the first tab.
    private func keepActiveTabVisible() {
        if !tabs.contains(where: { $0.id == activePresetID }) {
            activePresetID = tabs[0].id
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(PresetDocument(presets: presets)) {
            defaults.set(data, forKey: Key.presets)
        }
        defaults.set(activePresetID.uuidString, forKey: Key.active)
        defaults.set(vaultPath, forKey: Key.vault)
        defaults.set(windowSize.rawValue, forKey: Key.windowSize)
        defaults.set(allowJavaScriptQueries, forKey: Key.allowJavaScript)
        defaults.set(showsDueCountInMenuBar, forKey: Key.dueCount)
        defaults.set(showsDueTab, forKey: Key.dueTab)
        defaults.set(dueTabPosition.rawValue, forKey: Key.dueTabPosition)
        defaults.set(hasSeenOnboarding, forKey: Key.onboarding)
    }

    private static func loadPresets(from defaults: UserDefaults) -> [Preset] {
        if let data = defaults.data(forKey: Key.presets),
           let doc = try? JSONDecoder().decode(PresetDocument.self, from: data),
           !doc.presets.isEmpty {
            return doc.presets
        }
        // First launch: migrate the legacy single config if present, else start with the starter tabs.
        let file = defaults.string(forKey: Key.legacyFile)
        let heading = defaults.string(forKey: Key.legacyHeading) ?? ""
        if let file, !file.isEmpty {
            return [Preset(name: Preset.defaultName(file: file, heading: heading), file: file, heading: heading)]
        }
        return Preset.starterTabs()
    }
}
