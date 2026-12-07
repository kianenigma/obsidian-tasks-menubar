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

    func testStartsWithOneDefaultPresetOnCleanDefaults() {
        let store = PresetStore(defaults: freshDefaults())
        XCTAssertEqual(store.presets.count, 1)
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
        XCTAssertEqual(store.presets.count, 2)
        XCTAssertEqual(store.presets.last, added)
        XCTAssertEqual(store.activePreset.id, added.id)
    }

    func testRenameAndUpdate() {
        let store = PresetStore(defaults: freshDefaults())
        let id = store.presets[0].id
        store.rename(id, to: "Work")
        store.update(id, file: "Work.md", heading: "ASAP")
        XCTAssertEqual(store.presets[0].name, "Work")
        XCTAssertEqual(store.presets[0].file, "Work.md")
        XCTAssertEqual(store.presets[0].heading, "ASAP")
    }

    func testMovePreservesOrderBounds() {
        let store = PresetStore(defaults: freshDefaults())
        let a = store.presets[0].id
        let b = store.addPreset(name: "B", file: "b.md", heading: "").id
        let c = store.addPreset(name: "C", file: "c.md", heading: "").id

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
        let a = store.presets[0].id
        let b = store.addPreset(name: "B", file: "b.md", heading: "").id
        store.setActive(a)
        store.delete(a)
        XCTAssertEqual(store.presets.map(\.id), [b])
        XCTAssertEqual(store.activePreset.id, b, "deleting the active preset moves focus to a survivor")
    }

    func testDeletingLastPresetReseedsDefault() {
        let store = PresetStore(defaults: freshDefaults())
        store.delete(store.presets[0].id)
        XCTAssertEqual(store.presets.count, 1, "store is never empty")
    }

    func testSetVaultWipesPresetsAndSeedsDefault() {
        let store = PresetStore(defaults: freshDefaults())
        store.addPreset(name: "Inbox", file: "Inbox.md", heading: "")
        store.addPreset(name: "Work", file: "Work.md", heading: "ASAP")
        XCTAssertEqual(store.presets.count, 3)

        store.setVault("/Users/me/MyVault")
        XCTAssertEqual(store.vaultPath, "/Users/me/MyVault")
        XCTAssertEqual(store.presets.count, 1, "switching vaults gives a clean slate")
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
        XCTAssertEqual(other.presets.map(\.file), store.presets.map(\.file))
        XCTAssertEqual(other.activePreset.id, other.presets.first?.id, "import resets focus to the first tab")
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
}
