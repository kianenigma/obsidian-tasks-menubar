import XCTest
@testable import VaultKit

final class ObsidianVaultsTests: XCTestCase {
    private let registry = Data("""
    {
      "vaults": {
        "aaaa1111": {"path": "/Users/me/Notes", "ts": 1, "open": true},
        "bbbb2222": {"path": "/Users/me/Notes/Work", "ts": 2},
        "cccc3333": {"path": "/Users/me/Other Vault", "ts": 3},
        "broken": {"ts": 4}
      },
      "cli": true
    }
    """.utf8)

    private var vaults: [ObsidianVault] { ObsidianVaults.parse(registry) }

    func testParsesObsidiansVaultList() {
        XCTAssertEqual(vaults, [
            ObsidianVault(id: "aaaa1111", path: "/Users/me/Notes"),
            ObsidianVault(id: "bbbb2222", path: "/Users/me/Notes/Work"),
            ObsidianVault(id: "cccc3333", path: "/Users/me/Other Vault"),
        ])
    }

    func testUnreadableRegistryMeansNoVaults() {
        XCTAssertEqual(ObsidianVaults.parse(Data("not json".utf8)), [])
        XCTAssertEqual(ObsidianVaults.parse(Data("{}".utf8)), [])
        XCTAssertEqual(ObsidianVaults.load(from: URL(fileURLWithPath: "/nonexistent/obsidian.json")), [])
    }

    func testNoteInAVault() {
        let match = ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/Other Vault/Inbox.md"), in: vaults)
        XCTAssertEqual(match?.vault.id, "cccc3333")
        XCTAssertEqual(match?.path, "Inbox.md")
    }

    /// The folder chosen in the app is a subfolder of the vault: the note's path must be relative
    /// to the vault, not to the chosen folder.
    func testChosenFolderInsideAVault() {
        let match = ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/Other Vault/Projects/Web.md"), in: vaults)
        XCTAssertEqual(match?.vault.id, "cccc3333")
        XCTAssertEqual(match?.path, "Projects/Web.md")
    }

    func testInnermostVaultWins() {
        let match = ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/Notes/Work/ASAP.md"), in: vaults)
        XCTAssertEqual(match?.vault.id, "bbbb2222")
        XCTAssertEqual(match?.path, "ASAP.md")
    }

    func testVaultFolderItself() {
        let match = ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/Notes/"), in: vaults)
        XCTAssertEqual(match?.vault.id, "aaaa1111")
        XCTAssertEqual(match?.path, "")
    }

    func testFolderObsidianDoesNotKnow() {
        XCTAssertNil(ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/repo/TestVault/Inbox.md"), in: vaults))
        // A sibling whose name starts like a vault's is not inside it.
        XCTAssertNil(ObsidianVaults.locate(URL(fileURLWithPath: "/Users/me/Notes Archive/a.md"), in: vaults))
    }

    func testCaseInsensitiveLikeTheDefaultFileSystem() {
        let match = ObsidianVaults.locate(URL(fileURLWithPath: "/users/me/other vault/Inbox.md"), in: vaults)
        XCTAssertEqual(match?.vault.id, "cccc3333")
        XCTAssertEqual(match?.path, "Inbox.md")
    }

    func testSymlinkedFolderResolvesToTheVault() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("ObsidianVaultsTests-\(UUID().uuidString)")
        let real = temp.appendingPathComponent("Real Vault")
        let link = temp.appendingPathComponent("Link")
        try FileManager.default.createDirectory(at: real.appendingPathComponent("Daily"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        defer { try? FileManager.default.removeItem(at: temp) }
        try "x".write(to: real.appendingPathComponent("Daily/Today.md"), atomically: true, encoding: .utf8)

        let vault = ObsidianVault(id: "dddd4444", path: real.path)
        let match = ObsidianVaults.locate(link.appendingPathComponent("Daily/Today.md"), in: [vault])
        XCTAssertEqual(match?.vault, vault)
        XCTAssertEqual(match?.path, "Daily/Today.md")
    }

    func testLinkNamesTheVaultByID() {
        let url = ObsidianURL.open(vault: ObsidianVault(id: "cccc3333", path: "/Users/me/Other Vault"), file: "Projects/Web & Design.md")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "vault" }?.value, "cccc3333")
        XCTAssertEqual(items.first { $0.name == "file" }?.value, "Projects/Web & Design.md")
    }
}
