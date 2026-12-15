import Foundation

/// The latest release on GitHub, as the Releases API reports it.
public struct ReleaseInfo: Codable, Equatable, Sendable {
    /// The git tag, e.g. `v0.2.0`.
    public let tag: String
    /// The release's page on GitHub.
    public let url: URL
    /// Marked as a pre-release on GitHub.
    public let isPreRelease: Bool

    public init(tag: String, url: URL, isPreRelease: Bool = false) {
        self.tag = tag
        self.url = url
        self.isPreRelease = isPreRelease
    }

    public var version: AppVersion? { AppVersion(tag) }
}

/// Asks GitHub, at most once a day, whether a newer version of the app is out. This is the app's
/// only network request, and none is made while the check is off. It only finds out: it never
/// downloads or installs anything.
///
/// The setting, the time of the last check and the release it found are kept in `UserDefaults`,
/// so relaunching the app within a day doesn't ask again and still shows what was found.
@MainActor
public final class UpdateChecker {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public static let latestReleaseAPI = URL(string: "https://api.github.com/repos/kianenigma/obsidian-tasks-menubar/releases/latest")!
    public static let releasesPage = URL(string: "https://github.com/kianenigma/obsidian-tasks-menubar/releases/latest")!
    /// How long to wait between two checks.
    public static let interval: TimeInterval = 24 * 60 * 60
    /// How long to wait after a check that failed (offline at login, GitHub down) before trying
    /// again. Well under GitHub's limit of 60 requests an hour.
    public static let retryInterval: TimeInterval = 60 * 60

    /// The running app's version; nil when it can't be read, and then no update is ever offered.
    public let currentVersion: AppVersion?
    /// Check for new versions. On by default.
    public private(set) var isEnabled: Bool
    /// When GitHub was last asked (whether or not it answered).
    public private(set) var lastCheck: Date?
    /// The latest release GitHub reported, newer than this app or not.
    public private(set) var latestRelease: ReleaseInfo?
    /// Why the last check failed, or nil when it worked.
    public private(set) var lastError: String?
    public private(set) var isChecking = false

    private let defaults: UserDefaults
    private let fetch: Fetch

    private enum Key {
        static let enabled = "checksForUpdates"
        static let lastCheck = "lastUpdateCheck"
        static let lastError = "lastUpdateCheckError"
        static let latestRelease = "latestRelease"
    }

    public init(
        currentVersion: String?,
        defaults: UserDefaults = .standard,
        fetch: @escaping Fetch = { try await URLSession.shared.data(for: $0) }
    ) {
        self.currentVersion = currentVersion.flatMap(AppVersion.init)
        self.defaults = defaults
        self.fetch = fetch
        isEnabled = defaults.object(forKey: Key.enabled) as? Bool ?? true
        lastCheck = defaults.object(forKey: Key.lastCheck) as? Date
        lastError = defaults.string(forKey: Key.lastError)
        latestRelease = defaults.data(forKey: Key.latestRelease)
            .flatMap { try? JSONDecoder().decode(ReleaseInfo.self, from: $0) }
    }

    /// The release to tell the user about: a final (not pre-release) version newer than this app.
    /// Nil while the check is off.
    public var availableUpdate: ReleaseInfo? {
        guard isEnabled, let release = latestRelease, !release.isPreRelease,
              let latest = release.version, !latest.isPreRelease,
              let current = currentVersion, latest > current
        else { return nil }
        return release
    }

    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        defaults.set(enabled, forKey: Key.enabled)
    }

    /// True when the check is on and the last one was a day or more ago (an hour, if it failed),
    /// or there was none, or the clock went back since.
    public func isDue(now: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        guard let lastCheck else { return true }
        let wait = lastError == nil ? Self.interval : Self.retryInterval
        return now >= lastCheck.addingTimeInterval(wait) || now < lastCheck
    }

    /// Asks GitHub if a check is due (see `isDue`); otherwise keeps what the last check found.
    @discardableResult
    public func checkIfDue(now: Date = Date()) async -> ReleaseInfo? {
        guard isDue(now: now) else { return availableUpdate }
        return await check(now: now)
    }

    /// Asks GitHub now, whenever the last check was. Does nothing while the check is off.
    @discardableResult
    public func check(now: Date = Date()) async -> ReleaseInfo? {
        guard isEnabled, !isChecking else { return availableUpdate }
        isChecking = true
        defer { isChecking = false }
        // Counts even when it fails, so an outage or a rate limit doesn't mean asking again on
        // every panel open: a failed check is retried after `retryInterval`.
        lastCheck = now
        defaults.set(now, forKey: Key.lastCheck)

        var request = URLRequest(url: Self.latestReleaseAPI, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ObsidianTasksMenubar/\(currentVersion?.description ?? "unknown")", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await fetch(request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw CheckError.status(http.statusCode)
            }
            let release = try Self.parse(data)
            latestRelease = release
            if let encoded = try? JSONEncoder().encode(release) {
                defaults.set(encoded, forKey: Key.latestRelease)
            }
            lastError = nil
        } catch {
            lastError = (error as? CheckError)?.message ?? error.localizedDescription
        }
        defaults.set(lastError, forKey: Key.lastError)
        return availableUpdate
    }

    enum CheckError: Error {
        case status(Int)
        case unreadable

        var message: String {
            switch self {
            case .status(let code): "GitHub answered with HTTP \(code)."
            case .unreadable: "GitHub's answer couldn't be read."
            }
        }
    }

    /// Reads the Releases API's `releases/latest` answer. Only a GitHub page is accepted as the
    /// release's link; anything else falls back to the Releases page.
    static func parse(_ data: Data) throws -> ReleaseInfo {
        struct Payload: Decodable {
            let tag_name: String
            let html_url: String?
            let prerelease: Bool?
            let draft: Bool?
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw CheckError.unreadable
        }
        var url = releasesPage
        if let link = payload.html_url.flatMap(URL.init(string:)),
           link.scheme == "https", link.host == "github.com" {
            url = link
        }
        return ReleaseInfo(
            tag: payload.tag_name,
            url: url,
            isPreRelease: (payload.prerelease ?? false) || (payload.draft ?? false)
        )
    }
}
