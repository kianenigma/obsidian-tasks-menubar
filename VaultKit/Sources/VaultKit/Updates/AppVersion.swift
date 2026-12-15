import Foundation

/// A release version such as `0.10.0`, read from a git tag (`v0.10.0`) or the app's
/// `CFBundleShortVersionString`. Compared number by number, so `0.10.0` is newer than `0.9.1`,
/// and missing numbers count as zero (`1.2` == `1.2.0`).
///
/// A pre-release suffix (`0.2.0-beta.1`) is kept apart in `preRelease`; the update check ignores
/// pre-releases. Build metadata (`+abc`) is dropped.
public struct AppVersion: Comparable, Hashable, CustomStringConvertible, Sendable {
    public let numbers: [Int]
    /// The part after `-`, e.g. `beta.1`. Nil for a final release.
    public let preRelease: String?

    public var isPreRelease: Bool { preRelease != nil }

    /// Parses `1.2.3`, `v1.2.3`, `1.2`, `1.2.3-rc.1`, `1.2.3+build`. Nil for anything else.
    public init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        if let plus = text.firstIndex(of: "+") { text = String(text[..<plus]) }
        var preRelease: String?
        if let dash = text.firstIndex(of: "-") {
            let suffix = String(text[text.index(after: dash)...])
            guard !suffix.isEmpty else { return nil }
            preRelease = suffix
            text = String(text[..<dash])
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isASCII), part.allSatisfy(\.isNumber),
                  let number = Int(part) else { return nil }
            numbers.append(number)
        }
        self.numbers = numbers
        self.preRelease = preRelease
    }

    public var description: String {
        numbers.map(String.init).joined(separator: ".") + (preRelease.map { "-\($0)" } ?? "")
    }

    /// Numbers padded with zeros to the same length, so `1.2` and `1.2.0` compare equal.
    private static func padded(_ a: AppVersion, _ b: AppVersion) -> ([Int], [Int]) {
        let count = max(a.numbers.count, b.numbers.count)
        let pad = { (n: [Int]) in n + Array(repeating: 0, count: count - n.count) }
        return (pad(a.numbers), pad(b.numbers))
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool {
        let (x, y) = padded(a, b)
        return x == y && a.preRelease == b.preRelease
    }

    public func hash(into hasher: inout Hasher) {
        var trimmed = numbers
        while trimmed.last == 0 { trimmed.removeLast() }
        hasher.combine(trimmed)
        hasher.combine(preRelease)
    }

    /// Number by number; for equal numbers a pre-release comes before the final release
    /// (`1.0.0-beta` < `1.0.0`), and pre-release suffixes compare with numbers read as numbers
    /// (`beta.2` < `beta.10`), then as plain text, so `rc.01` and `rc.1` still have an order.
    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        let (x, y) = padded(a, b)
        if x != y { return x.lexicographicallyPrecedes(y) }
        switch (a.preRelease, b.preRelease) {
        case (nil, _): return false
        case (_, nil): return true
        case let (p?, q?):
            switch p.compare(q, options: .numeric) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return p < q
            }
        }
    }
}
