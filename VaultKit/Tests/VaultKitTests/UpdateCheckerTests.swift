import XCTest
@testable import VaultKit

final class AppVersionTests: XCTestCase {
    private func v(_ s: String) -> AppVersion { AppVersion(s)! }

    func testComparesNumberByNumberNotAsText() {
        XCTAssertGreaterThan(v("0.10.0"), v("0.9.1"))
        XCTAssertGreaterThan(v("1.0.0"), v("0.99.99"))
        XCTAssertGreaterThan(v("0.2.0"), v("0.1.9"))
        XCTAssertLessThan(v("0.1.0"), v("0.1.1"))
        XCTAssertFalse(v("0.1.0") < v("0.1.0"))
    }

    func testMissingNumbersCountAsZero() {
        XCTAssertEqual(v("1.2"), v("1.2.0"))
        XCTAssertEqual(v("1.2").hashValue, v("1.2.0").hashValue)
        XCTAssertGreaterThan(v("1.2.1"), v("1.2"))
    }

    func testReadsTagsWithAPrefixAndSuffixes() {
        XCTAssertEqual(v("v0.2.0"), v("0.2.0"))
        XCTAssertEqual(v(" V1.0 "), v("1.0.0"))
        XCTAssertEqual(v("1.0.0+abc"), v("1.0.0"))
        XCTAssertEqual(v("0.2.0-beta.1").preRelease, "beta.1")
        XCTAssertTrue(v("v0.1.0-rc.1").isPreRelease)
        XCTAssertFalse(v("0.1.0").isPreRelease)
        XCTAssertEqual(v("v0.2.0-rc.1").description, "0.2.0-rc.1")
    }

    func testPreReleaseComesBeforeItsFinalRelease() {
        XCTAssertLessThan(v("0.2.0-rc.1"), v("0.2.0"))
        XCTAssertLessThan(v("0.2.0-beta.2"), v("0.2.0-beta.10"))
        // Equal by number but not the same text: still exactly one way round.
        XCTAssertNotEqual(v("0.2.0-rc.01"), v("0.2.0-rc.1"))
        XCTAssertNotEqual(v("0.2.0-rc.01") < v("0.2.0-rc.1"), v("0.2.0-rc.1") < v("0.2.0-rc.01"))
        XCTAssertGreaterThan(v("0.2.0-rc.1"), v("0.1.9"))
    }

    func testRejectsWhatIsntAVersion() {
        for text in ["", "v", "latest", "1..2", "1.2.", ".1", "1.x", "1.2.3-", "1.2.3.4.5", "١.٢"] {
            XCTAssertNil(AppVersion(text), text)
        }
    }
}

@MainActor
final class UpdateCheckerTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "UpdateCheckerTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    /// Answers like the Releases API and counts the requests made.
    private final class FakeGitHub: @unchecked Sendable {
        var tag = "v0.2.0"
        var prerelease = false
        var status = 200
        var requests: [URLRequest] = []

        var fetch: UpdateChecker.Fetch {
            { [self] request in
                requests.append(request)
                let body = """
                {"tag_name": "\(tag)", "html_url": "https://github.com/kianenigma/obsidian-tasks-menubar/releases/tag/\(tag)", "prerelease": \(prerelease), "draft": false}
                """
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
                return (Data(body.utf8), response)
            }
        }
    }

    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testFindsANewerRelease() async {
        let github = FakeGitHub()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: freshDefaults(), fetch: github.fetch)
        let update = await checker.checkIfDue(now: start)
        XCTAssertEqual(update?.tag, "v0.2.0")
        XCTAssertEqual(update?.url.absoluteString, "https://github.com/kianenigma/obsidian-tasks-menubar/releases/tag/v0.2.0")
        XCTAssertEqual(github.requests.count, 1)
        XCTAssertEqual(github.requests.first?.url, UpdateChecker.latestReleaseAPI)
        XCTAssertEqual(checker.lastCheck, start)
        XCTAssertNil(checker.lastError)
    }

    func testNothingToShowWhenUpToDateOrAhead() async {
        let github = FakeGitHub()
        for current in ["0.2.0", "0.2", "0.3.0"] {
            let checker = UpdateChecker(currentVersion: current, defaults: freshDefaults(), fetch: github.fetch)
            let update = await checker.check(now: start)
            XCTAssertNil(update, current)
            XCTAssertEqual(checker.latestRelease?.tag, "v0.2.0")
        }
    }

    func testIgnoresPreReleases() async {
        let github = FakeGitHub()
        github.tag = "v0.3.0-beta.1"
        let checker = UpdateChecker(currentVersion: "0.2.0", defaults: freshDefaults(), fetch: github.fetch)
        let byTag = await checker.check(now: start)
        XCTAssertNil(byTag)

        github.tag = "v0.3.0"
        github.prerelease = true
        let byFlag = await checker.check(now: start.addingTimeInterval(day))
        XCTAssertNil(byFlag)
    }

    func testNoRequestWhenTheCheckIsOff() async {
        let github = FakeGitHub()
        let defaults = freshDefaults()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        checker.setEnabled(false)
        XCTAssertFalse(checker.isDue(now: start))
        let dueResult = await checker.checkIfDue(now: start)
        let nowResult = await checker.check(now: start)
        XCTAssertNil(dueResult)
        XCTAssertNil(nowResult)
        XCTAssertTrue(github.requests.isEmpty)
        XCTAssertNil(checker.lastCheck)

        // The setting is kept: a relaunch doesn't ask either.
        let relaunched = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        XCTAssertFalse(relaunched.isEnabled)
        await relaunched.checkIfDue(now: start)
        XCTAssertTrue(github.requests.isEmpty)
    }

    func testTurningItOffHidesWhatWasFound() async {
        let github = FakeGitHub()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: freshDefaults(), fetch: github.fetch)
        await checker.check(now: start)
        XCTAssertNotNil(checker.availableUpdate)
        checker.setEnabled(false)
        XCTAssertNil(checker.availableUpdate)
    }

    func testAsksAtMostOnceADay() async {
        let github = FakeGitHub()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: freshDefaults(), fetch: github.fetch)
        await checker.checkIfDue(now: start)
        let later = await checker.checkIfDue(now: start.addingTimeInterval(day - 60))
        XCTAssertEqual(github.requests.count, 1)
        XCTAssertEqual(later?.tag, "v0.2.0", "keeps showing what the last check found")

        await checker.checkIfDue(now: start.addingTimeInterval(day))
        XCTAssertEqual(github.requests.count, 2)
    }

    func testAsksAgainWhenTheClockWentBack() async {
        let github = FakeGitHub()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: freshDefaults(), fetch: github.fetch)
        await checker.checkIfDue(now: start)
        XCTAssertTrue(checker.isDue(now: start.addingTimeInterval(-60)))
    }

    func testRelaunchWithinADayKeepsTheResultWithoutAsking() async {
        let github = FakeGitHub()
        let defaults = freshDefaults()
        await UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch).check(now: start)

        let relaunched = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        let update = await relaunched.checkIfDue(now: start.addingTimeInterval(3600))
        XCTAssertEqual(update?.tag, "v0.2.0")
        XCTAssertEqual(github.requests.count, 1)

        // After updating the app, the same stored release is no longer news.
        let updated = UpdateChecker(currentVersion: "0.2.0", defaults: defaults, fetch: github.fetch)
        XCTAssertNil(updated.availableUpdate)
    }

    func testAFailedCheckKeepsTheLastResultAndRetriesAfterAnHour() async {
        let github = FakeGitHub()
        let defaults = freshDefaults()
        let checker = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        await checker.check(now: start)
        github.status = 403
        let failedAt = start.addingTimeInterval(day)
        let update = await checker.check(now: failedAt)
        XCTAssertEqual(update?.tag, "v0.2.0")
        XCTAssertEqual(checker.lastError, "GitHub answered with HTTP 403.")
        XCTAssertFalse(checker.isDue(now: failedAt.addingTimeInterval(60)))

        // The failure is remembered across a relaunch, so Settings doesn't say "Up to date".
        let relaunched = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        XCTAssertEqual(relaunched.lastError, "GitHub answered with HTTP 403.")
        XCTAssertTrue(relaunched.isDue(now: failedAt.addingTimeInterval(UpdateChecker.retryInterval)))

        github.status = 200
        await relaunched.checkIfDue(now: failedAt.addingTimeInterval(UpdateChecker.retryInterval))
        XCTAssertNil(relaunched.lastError)
        XCTAssertFalse(relaunched.isDue(now: failedAt.addingTimeInterval(2 * UpdateChecker.retryInterval)))
    }

    func testAnOfflineLaunchIsRetriedWithinTheDay() async {
        let github = FakeGitHub()
        let offline: UpdateChecker.Fetch = { _ in throw URLError(.notConnectedToInternet) }
        let defaults = freshDefaults()
        await UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: offline).check(now: start)

        let online = UpdateChecker(currentVersion: "0.1.0", defaults: defaults, fetch: github.fetch)
        XCTAssertNotNil(online.lastError)
        let update = await online.checkIfDue(now: start.addingTimeInterval(UpdateChecker.retryInterval))
        XCTAssertEqual(update?.tag, "v0.2.0")
        XCTAssertEqual(github.requests.count, 1)
    }

    func testNoUpdateOfferedWhenTheAppsVersionIsUnknown() async {
        let github = FakeGitHub()
        let checker = UpdateChecker(currentVersion: nil, defaults: freshDefaults(), fetch: github.fetch)
        let update = await checker.check(now: start)
        XCTAssertNil(update)
    }

    func testParsesTheReleasesAPIAnswer() throws {
        let json = """
        {"tag_name": "v0.2.0", "html_url": "https://github.com/kianenigma/obsidian-tasks-menubar/releases/tag/v0.2.0", "prerelease": false, "draft": false, "name": "v0.2.0", "assets": []}
        """
        let release = try UpdateChecker.parse(Data(json.utf8))
        XCTAssertEqual(release, ReleaseInfo(
            tag: "v0.2.0",
            url: URL(string: "https://github.com/kianenigma/obsidian-tasks-menubar/releases/tag/v0.2.0")!
        ))
        XCTAssertEqual(release.version, AppVersion("0.2.0"))
    }

    func testOnlyLinksToGitHub() throws {
        let json = #"{"tag_name": "v0.2.0", "html_url": "http://example.com/release"}"#
        XCTAssertEqual(try UpdateChecker.parse(Data(json.utf8)).url, UpdateChecker.releasesPage)
    }

    func testRejectsAnAnswerWithoutATag() {
        XCTAssertThrowsError(try UpdateChecker.parse(Data(#"{"message": "Not Found"}"#.utf8)))
    }
}
