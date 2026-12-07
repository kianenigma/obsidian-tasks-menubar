import XCTest
@testable import VaultKit

final class PresetStoreTests: XCTestCase {
    /// Each test gets its own isolated UserDefaults suite so nothing leaks between tests
    /// or into the real app domain.
    private func freshDefaults(_ name: String = UUID().uuidString) -> UserDefaults {
        let d = UserDefaults(suiteName: "PresetStoreTests-\(name)")!
        d.removePersistentDomain(forName: "PresetStoreTests-\(name)")
        return d
    }

    func testStartsWithTheStarterQueryTabsOnCleanDefaults() {
        let store = PresetStore(defaults: freshDefaults())
        XCTAssertEqual(store.presets.map(\.name), ["Today", "Overdue", "Next 7 days"])
        XCTAssertTrue(store.presets.allSatisfy { $0.kind == .query && !$0.query.isEmpty })
        XCTAssertEqual(store.activePreset.id, store.presets[0].id)
    }

    func testMigratesLegacySingleConfigIntoOnePreset() {
        let d = freshDefaults("legacy")
        d.set("Notes/ASAP.md", forKey: "selectedFile")
        d.set("Today", forKey: "selectedHeading")

        let store = PresetStore(defaults: d)
        XCTAssertEqual(store.presets.count, 1)
        XCTAssertEqual(store.presets[0].file, "Notes/ASAP.md")
        XCTAssertEqual(store.presets[0].heading, "Today")
    }

    func testAddAppendsAndActivates() {
        let store = PresetStore(defaults: freshDefaults())
        let added = store.addPreset(name: "Inbox", file: "Inbox.md", heading: "")
        XCTAssertEqual(store.presets.count, 4)
        XCTAssertEqual(store.presets.last, added)
        XCTAssertEqual(store.activePreset.id, added.id)
    }

    func testRenameAndUpdate() {
        let store = PresetStore(defaults: freshDefaults())
        let id = store.addPreset(name: "Note", file: "a.md", heading: "").id
        store.rename(id, to: "Work")
        store.update(id, file: "Work.md", heading: "ASAP")
        XCTAssertEqual(store.activePreset.name, "Work")
        XCTAssertEqual(store.activePreset.file, "Work.md")
        XCTAssertEqual(store.activePreset.heading, "ASAP")
    }

    func testSwitchingKindKeepsTheOtherKindsSettings() {
        let store = PresetStore(defaults: freshDefaults())
        let id = store.addPreset(name: "Work", file: "Work.md", heading: "ASAP").id
        store.setKind(id, to: .query)
        store.update(id, query: "not done\ntag includes #work")
        XCTAssertEqual(store.activePreset.kind, .query)

        store.setKind(id, to: .note)
        XCTAssertEqual(store.activePreset.kind, .note)
        XCTAssertEqual(store.activePreset.file, "Work.md")
        XCTAssertEqual(store.activePreset.query, "not done\ntag includes #work")
    }

    func testMovePreservesOrderBounds() {
        let store = PresetStore(defaults: freshDefaults())
        let a = store.addPreset(name: "A", file: "a.md", heading: "").id
        let b = store.addPreset(name: "B", file: "b.md", heading: "").id
        let c = store.addPreset(name: "C", file: "c.md", heading: "").id
        for starter in store.presets where ![a, b, c].contains(starter.id) { store.delete(starter.id) }

        store.moveDown(a)                      // a,b,c -> b,a,c
        XCTAssertEqual(store.presets.map(\.id), [b, a, c])
        store.moveUp(c)                         // b,a,c -> b,c,a
        XCTAssertEqual(store.presets.map(\.id), [b, c, a])

        store.moveUp(b)                         // already first: no-op
        XCTAssertEqual(store.presets.map(\.id), [b, c, a])
        store.moveDown(a)                       // already last: no-op
        XCTAssertEqual(store.presets.map(\.id), [b, c, a])
    }

    func testDeleteKeepsActiveValid() {
        let store = PresetStore(defaults: freshDefaults())
        let a = store.addPreset(name: "A", file: "a.md", heading: "").id
        let b = store.addPreset(name: "B", file: "b.md", heading: "").id
        for starter in store.presets where ![a, b].contains(starter.id) { store.delete(starter.id) }
        store.setActive(a)
        store.delete(a)
        XCTAssertEqual(store.presets.map(\.id), [b])
        XCTAssertEqual(store.activePreset.id, b, "deleting the active preset moves focus to a survivor")
    }

    func testDeletingLastPresetReseedsTheStarterTabs() {
        let store = PresetStore(defaults: freshDefaults())
        for preset in store.presets.dropLast() { store.delete(preset.id) }
        XCTAssertEqual(store.presets.count, 1)
        store.delete(store.presets[0].id)
        XCTAssertEqual(store.presets.map(\.name), ["Today", "Overdue", "Next 7 days"], "store is never empty")
    }

    func testSetVaultWipesPresetsAndSeedsTheStarterTabs() {
        let store = PresetStore(defaults: freshDefaults())
        store.addPreset(name: "Inbox", file: "Inbox.md", heading: "")
        store.addPreset(name: "Work", file: "Work.md", heading: "ASAP")
        XCTAssertEqual(store.presets.count, 5)

        store.setVault("/Users/me/MyVault")
        XCTAssertEqual(store.vaultPath, "/Users/me/MyVault")
        XCTAssertEqual(store.presets.map(\.name), ["Today", "Overdue", "Next 7 days"], "switching vaults gives a clean slate")
        XCTAssertEqual(store.activePreset.name, "Today")
    }

    func testDefaultsToCompactWindowSize() {
        let store = PresetStore(defaults: freshDefaults())
        XCTAssertEqual(store.windowSize, .compact)
    }

    func testWindowSizeIsPersistedAndSurvivesVaultChange() {
        let d = freshDefaults("winsize")
        let store = PresetStore(defaults: d)
        store.setWindowSize(.large)
        store.setVault("/Users/me/Other")   // wipes tabs, but display size is not vault config

        XCTAssertEqual(store.windowSize, .large, "changing vault keeps the window-size preference")
        XCTAssertEqual(PresetStore(defaults: d).windowSize, .large, "window size persists across launches")
    }

    func testWindowSizeWidthGrowsMoreThanHeight() {
        // Width should step up meaningfully; height stays almost the same.
        XCTAssertLessThan(WindowSizePreset.compact.width, WindowSizePreset.normal.width)
        XCTAssertLessThan(WindowSizePreset.normal.width, WindowSizePreset.large.width)

        let widthSpread = WindowSizePreset.large.width - WindowSizePreset.compact.width
        let heightSpread = WindowSizePreset.large.height - WindowSizePreset.compact.height
        XCTAssertGreaterThan(widthSpread, heightSpread)
    }

    func testPersistsAcrossInstances() {
        let d = freshDefaults("persist")
        let store = PresetStore(defaults: d)
        store.addPreset(name: "Inbox", file: "Inbox.md", heading: "")
        let expectedIDs = store.presets.map(\.id)
        let expectedActive = store.activePreset.id

        let reloaded = PresetStore(defaults: d)
        XCTAssertEqual(reloaded.presets.map(\.id), expectedIDs)
        XCTAssertEqual(reloaded.activePreset.id, expectedActive)
    }

    func testExportExcludesVaultPathAndImportReplaces() throws {
        let store = PresetStore(defaults: freshDefaults())
        store.setVault("/Users/me/SampleVault")   // wipes to one seeded default
        store.addPreset(name: "Inbox", file: "Inbox.md", heading: "")
        store.addPreset(name: "Dash", file: "Dashboard.md", heading: "Today")

        let data = try store.exportData()
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("/Users/me/SampleVault"), "export must not leak the vault path")

        // Fresh store on a different vault; import should replace its presets wholesale.
        let other = PresetStore(defaults: freshDefaults("import"))
        other.setVault("/Users/me/RealVault")
        try other.importData(data)

        XCTAssertEqual(other.vaultPath, "/Users/me/RealVault", "import keeps the current vault")
        XCTAssertEqual(other.presets, store.presets, "query tabs and note tabs both survive export/import")
        XCTAssertEqual(other.activePreset.id, other.presets.first?.id, "import resets focus to the first tab")
        XCTAssertTrue(text.contains("\"version\" : 2"), text)
    }

    /// An export from before query tabs existed (version 1: no `kind`, no `query`).
    private let versionOneExport = """
    {
      "presets" : [
        {
          "file" : "Dashboard.md",
          "heading" : "",
          "id" : "6F1C1D2E-1111-4E44-9A55-0123456789AB",
          "name" : "Dashboard"
        },
        {
          "file" : "Notes/ASAP.md",
          "heading" : "Today",
          "id" : "6F1C1D2E-2222-4E44-9A55-0123456789AB",
          "name" : "ASAP"
        }
      ],
      "version" : 1
    }
    """

    func testVersionOneExportsImportAsNoteTabs() throws {
        let store = PresetStore(defaults: freshDefaults())
        try store.importData(Data(versionOneExport.utf8))
        XCTAssertEqual(store.presets.map(\.kind), [.note, .note])
        XCTAssertEqual(store.presets.map(\.file), ["Dashboard.md", "Notes/ASAP.md"])
        XCTAssertEqual(store.presets.map(\.heading), ["", "Today"])
        XCTAssertEqual(store.presets.map(\.query), ["", ""])
    }

    func testTabsSavedByAnOlderVersionLoadAsNoteTabs() {
        let d = freshDefaults()
        d.set(Data(versionOneExport.utf8), forKey: "presets.v1")
        d.set("6F1C1D2E-2222-4E44-9A55-0123456789AB", forKey: "activePresetID")

        let store = PresetStore(defaults: d)
        XCTAssertEqual(store.presets.map(\.name), ["Dashboard", "ASAP"])
        XCTAssertEqual(store.presets.map(\.kind), [.note, .note])
        XCTAssertEqual(store.activePreset.name, "ASAP")

        // Saved again in the new format, and still the same tabs on the next launch.
        store.update(store.activePresetID, query: "not done")
        XCTAssertEqual(PresetStore(defaults: d).presets, store.presets)
    }

    func testQueryTabsSurviveRestart() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        let added = store.addPreset(Preset(name: "Work", query: "not done\ntag includes #work"))
        let reloaded = PresetStore(defaults: d)
        XCTAssertEqual(reloaded.activePreset, added)
        XCTAssertEqual(reloaded.presets, store.presets)
    }

    func testImportRejectsGarbage() {
        let store = PresetStore(defaults: freshDefaults())
        XCTAssertThrowsError(try store.importData(Data("not json".utf8)))
    }

    // MARK: - Migration across preferences domains (bundle-ID rename)

    func testMigrateCopiesSettingsIntoUnusedDomain() {
        let old = freshDefaults()
        let oldStore = PresetStore(defaults: old)
        oldStore.setVault("/Users/me/Vault")
        oldStore.addPreset(name: "Inbox", file: "Inbox.md", heading: "Today")
        oldStore.setWindowSize(.large)

        let new = freshDefaults()
        XCTAssertTrue(PresetStore.migrate(from: old, to: new))

        let migrated = PresetStore(defaults: new)
        XCTAssertEqual(migrated.vaultPath, "/Users/me/Vault")
        XCTAssertEqual(migrated.presets, oldStore.presets)
        XCTAssertEqual(migrated.activePresetID, oldStore.activePresetID)
        XCTAssertEqual(migrated.windowSize, .large)
    }

    func testMigrateNeverOverwritesAnUsedDomain() {
        let old = freshDefaults()
        PresetStore(defaults: old).setVault("/Users/me/Old")

        let new = freshDefaults()
        PresetStore(defaults: new).setVault("/Users/me/New")

        XCTAssertFalse(PresetStore.migrate(from: old, to: new))
        XCTAssertEqual(PresetStore(defaults: new).vaultPath, "/Users/me/New")
    }

    func testMigrateFromEmptySourceIsANoOp() {
        let new = freshDefaults()
        XCTAssertFalse(PresetStore.migrate(from: freshDefaults(), to: new))
        XCTAssertNil(new.object(forKey: "vaultPath"))
    }

    func testJavaScriptQueriesSettingPersistsAndResetsOnVaultChange() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        XCTAssertFalse(store.allowJavaScriptQueries, "off by default, like the Tasks plugin")
        store.setVault("/Users/me/Vault")
        store.setAllowJavaScriptQueries(true)
        XCTAssertTrue(PresetStore(defaults: d).allowJavaScriptQueries)

        store.setVault("/Users/me/Other")
        XCTAssertFalse(store.allowJavaScriptQueries, "a new vault starts untrusted")
        XCTAssertFalse(PresetStore(defaults: d).allowJavaScriptQueries)
    }

    func testMenuBarCountSettingIsOffByDefaultAndPersists() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        XCTAssertFalse(store.showsDueCountInMenuBar)
        store.setShowsDueCountInMenuBar(true)
        XCTAssertTrue(PresetStore(defaults: d).showsDueCountInMenuBar)
        store.setVault("/Users/me/Other")
        XCTAssertTrue(PresetStore(defaults: d).showsDueCountInMenuBar, "a display preference, kept across vaults")
    }

    func testDueTabShowsOnlyWithTheMenuBarCount() {
        let store = PresetStore(defaults: freshDefaults())
        XCTAssertTrue(store.showsDueTab, "on by default; it appears once the count is on")
        XCTAssertEqual(store.tabs, store.presets, "the count is off by default")

        store.setShowsDueCountInMenuBar(true)
        XCTAssertEqual(store.tabs.map(\.name), ["Overdue & today", "Today", "Overdue", "Next 7 days"])
        XCTAssertEqual(store.presets.count, 3, "never stored with the user's tabs")
        XCTAssertFalse(String(decoding: try! store.exportData(), as: UTF8.self).contains(Preset.dueTabID.uuidString), "never exported")

        store.setShowsDueTab(false)
        XCTAssertEqual(store.tabs, store.presets)
    }

    func testDueTabPositionPersists() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        store.setShowsDueCountInMenuBar(true)
        XCTAssertEqual(store.dueTabPosition, .first)
        store.setDueTabPosition(.last)
        XCTAssertEqual(store.tabs.last?.id, Preset.dueTabID)

        let reloaded = PresetStore(defaults: d)
        XCTAssertEqual(reloaded.dueTabPosition, .last)
        reloaded.setShowsDueTab(false)
        XCTAssertFalse(PresetStore(defaults: d).showsDueTab)
    }

    func testDueTabCanBeActiveAndFallsBackWhenHidden() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        store.setActive(Preset.dueTabID)
        XCTAssertNotEqual(store.activePresetID, Preset.dueTabID, "can't select a tab that isn't shown")

        store.setShowsDueCountInMenuBar(true)
        store.setActive(Preset.dueTabID)
        XCTAssertTrue(store.activePreset.isDueTab)
        XCTAssertTrue(PresetStore(defaults: d).activePreset.isDueTab, "remembered across launches")

        store.delete(store.presets[1].id)
        XCTAssertTrue(store.activePreset.isDueTab, "deleting another tab keeps it selected")

        store.setShowsDueCountInMenuBar(false)
        XCTAssertEqual(store.activePresetID, store.presets[0].id)
        XCTAssertEqual(PresetStore(defaults: d).activePresetID, store.presets[0].id)
    }

    func testOnboardingIsShownOnceAndSurvivesVaultChanges() {
        let d = freshDefaults()
        let store = PresetStore(defaults: d)
        XCTAssertFalse(store.hasSeenOnboarding, "a new install sees the welcome guide")
        store.markOnboardingSeen()
        XCTAssertTrue(PresetStore(defaults: d).hasSeenOnboarding)
        store.setVault("/Users/me/Other")
        XCTAssertTrue(PresetStore(defaults: d).hasSeenOnboarding, "about the app, not the vault")
    }
}
