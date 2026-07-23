import XCTest
@testable import VaultKit

final class ObsidianURLTests: XCTestCase {
    func testOpenVault() {
        let url = ObsidianURL.openVault(named: "My Vault")
        XCTAssertEqual(url.scheme, "obsidian")
        XCTAssertEqual(url.host, "open")
        XCTAssertEqual(url.absoluteString, "obsidian://open?vault=My%20Vault")
    }

    func testOpenNoteKeepsExactRelativePath() {
        let url = ObsidianURL.open(vaultName: "Vault", file: "Projects/Sidecar.md")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "file" }?.value, "Projects/Sidecar.md")
    }

    func testAdvancedURICarriesHeading() {
        let url = ObsidianURL.advancedURI(vaultName: "Vault", file: "Inbox.md", heading: "Today")
        XCTAssertEqual(url.host, "adv-uri")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "filepath" }?.value, "Inbox.md")
        XCTAssertEqual(items.first { $0.name == "heading" }?.value, "Today")
    }

    func testAdvancedURIOmitsEmptyHeading() {
        let url = ObsidianURL.advancedURI(vaultName: "Vault", file: "Inbox.md", heading: nil)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertNil(items.first { $0.name == "heading" })
    }
}
