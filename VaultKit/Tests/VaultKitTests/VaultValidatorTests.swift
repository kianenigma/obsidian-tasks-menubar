import XCTest
@testable import VaultKit

final class VaultValidatorTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vaultkit-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testRejectsNonFolder() {
        let file = tempDir.appendingPathComponent("notes.md")
        try? "hi".data(using: .utf8)?.write(to: file)
        let result = VaultValidator.validate(folder: file)
        XCTAssertFalse(result.isVault)
        XCTAssertNotNil(result.rejectionReason)
    }

    func testRejectsFolderWithoutObsidianDir() {
        let result = VaultValidator.validate(folder: tempDir)
        XCTAssertFalse(result.isVault)
        XCTAssertEqual(result.rejectionReason, "No .obsidian/ folder — this isn't an Obsidian vault.")
    }

    func testAcceptsValidVaultWithoutTasksPlugin() throws {
        try FileManager.default.createDirectory(at: tempDir.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
        let result = VaultValidator.validate(folder: tempDir)
        XCTAssertTrue(result.isVault)
        XCTAssertEqual(result.tasksPlugin, .absent)
        XCTAssertFalse(result.hasTasksPlugin)
    }

    func testPluginFolderWithoutEnablingCountsAsInstalledNotEnabled() throws {
        // Files present but not listed in community-plugins.json → disabled. Previously this was a
        // false positive ("has Tasks plugin"); now it's correctly reported as installed-but-not-enabled.
        let pluginPath = tempDir.appendingPathComponent(".obsidian/plugins/obsidian-tasks-plugin")
        try FileManager.default.createDirectory(at: pluginPath, withIntermediateDirectories: true)
        let result = VaultValidator.validate(folder: tempDir)
        XCTAssertEqual(result.tasksPlugin, .installed)
        XCTAssertFalse(result.hasTasksPlugin)
    }

    func testEnabledViaCommunityPluginsJson() throws {
        try FileManager.default.createDirectory(at: tempDir.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
        let json = #"["obsidian-tasks-plugin","another-plugin"]"#
        try json.data(using: .utf8)!.write(to: tempDir.appendingPathComponent(".obsidian/community-plugins.json"))
        let result = VaultValidator.validate(folder: tempDir)
        XCTAssertEqual(result.tasksPlugin, .enabled)
        XCTAssertTrue(result.hasTasksPlugin)
    }

    func testMalformedCommunityPluginsJsonFallsBackToInstalledState() throws {
        try FileManager.default.createDirectory(
            at: tempDir.appendingPathComponent(".obsidian/plugins/obsidian-tasks-plugin"),
            withIntermediateDirectories: true)
        try "{ not valid json".data(using: .utf8)!
            .write(to: tempDir.appendingPathComponent(".obsidian/community-plugins.json"))
        let result = VaultValidator.validate(folder: tempDir)
        // Can't confirm "enabled" from broken JSON, but the files are there → installed.
        XCTAssertEqual(result.tasksPlugin, .installed)
    }
}
