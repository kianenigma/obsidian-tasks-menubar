import XCTest
@testable import VaultKit

final class VaultDetectionFixtureTests: XCTestCase {
    private var fixtures: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
    }

    private func validate(_ name: String) throws -> VaultValidationResult {
        let url = fixtures.appendingPathComponent(name)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "missing fixture \(name)")
        return VaultValidator.validate(folder: url)
    }

    func testEnabledVault() throws {
        let result = try validate("EnabledVault")
        XCTAssertTrue(result.isVault)
        XCTAssertEqual(result.tasksPlugin, .enabled)
        XCTAssertTrue(result.hasTasksPlugin)
    }

    func testInstalledButNotEnabledVault() throws {
        let result = try validate("InstalledNotEnabledVault")
        XCTAssertTrue(result.isVault)
        XCTAssertEqual(result.tasksPlugin, .installed)
        XCTAssertFalse(result.hasTasksPlugin)
    }

    func testObsidianVaultWithoutTasksPlugin() throws {
        let result = try validate("NoTasksPluginVault")
        XCTAssertTrue(result.isVault)
        XCTAssertEqual(result.tasksPlugin, .absent)
    }

    func testMalformedPluginsListFallsBackToInstalled() throws {
        let result = try validate("MalformedPluginsVault")
        XCTAssertTrue(result.isVault)
        XCTAssertEqual(result.tasksPlugin, .installed)
    }

    func testPlainFolderIsNotAVaultButStillImportable() throws {
        let result = try validate("PlainMarkdownFolder")
        XCTAssertFalse(result.isVault)
        XCTAssertNotNil(result.rejectionReason)

        let tasks = VaultScanner.scan(root: fixtures.appendingPathComponent("PlainMarkdownFolder"))
        XCTAssertEqual(tasks.count, 2)
    }
}
