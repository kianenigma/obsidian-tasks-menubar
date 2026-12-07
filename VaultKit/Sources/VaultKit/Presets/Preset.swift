import Foundation

/// One tab in the menu-bar app: either a note (a file + optional heading, whose task lines and
/// `tasks` query blocks are shown) or a Tasks query run against the whole vault.
/// A value type shared across platforms; the UI layers own presentation, this owns identity.
public struct Preset: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Show a note (optionally one heading of it).
        case note
        /// Run `query` (the text of a ```` ```tasks ```` block) against the whole vault.
        case query
    }

    public var id: UUID
    /// User-facing tab label.
    public var name: String
    public var kind: Kind
    /// Vault-relative markdown file, e.g. `Dashboard.md`. Used by `.note` tabs.
    public var file: String
    /// Restrict the list to this heading; `""` means the whole file. Used by `.note` tabs.
    public var heading: String
    /// Tasks query text, one instruction per line. Used by `.query` tabs.
    public var query: String

    public init(id: UUID = UUID(), name: String, file: String, heading: String = "") {
        self.init(id: id, name: name, kind: .note, file: file, heading: heading, query: "")
    }

    public init(id: UUID = UUID(), name: String, query: String) {
        self.init(id: id, name: name, kind: .query, file: "", heading: "", query: query)
    }

    public init(id: UUID = UUID(), name: String, kind: Kind, file: String, heading: String, query: String) {
        self.id = id
        self.name = name
        self.kind = kind
        self.file = file
        self.heading = heading
        self.query = query
    }

    /// A readable tab label derived from a file/heading when the user hasn't named one.
    public static func defaultName(file: String, heading: String) -> String {
        let base = ((file as NSString).lastPathComponent as NSString).deletingPathExtension
        let stem = base.isEmpty ? "Untitled" : base
        return heading.isEmpty ? stem : "\(stem) › \(heading)"
    }

    /// Tabs a new user starts with, so the app shows something useful without a dashboard note.
    public static func starterTabs() -> [Preset] {
        [
            Preset(name: "Today", query: "not done\ndue today\nsort by priority"),
            Preset(name: "Overdue", query: "not done\ndue before today\nsort by due"),
            Preset(name: "Next 7 days", query: "not done\ndue after today\ndue before in 8 days\ngroup by due"),
        ]
    }

    // MARK: - The due tab

    /// Fixed id of the automatic tab listing the tasks behind the menu-bar count.
    public static let dueTabID = UUID(uuidString: "D0E0D0E0-0000-4000-8000-0000000000D1")!

    /// The automatic tab that lists the tasks behind the menu-bar count (open tasks due today or
    /// earlier). Shown in the panel when the count is on; never stored, edited or exported. Its
    /// rows come from `TaskListBuilder.buildDueTab`, not from `query`; the query is the closest
    /// Tasks equivalent, so a tab added while this one is selected starts from it.
    public static let dueTab = Preset(
        id: dueTabID,
        name: "Overdue & today",
        query: "not done\ndue before tomorrow\nsort by due"
    )

    /// True for the automatic due tab (see `dueTab`).
    public var isDueTab: Bool { id == Self.dueTabID }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, file, heading, query
    }

    /// Tabs saved or exported before query tabs existed have no `kind` or `query`: they're notes.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .note
        file = try c.decodeIfPresent(String.self, forKey: .file) ?? ""
        heading = try c.decodeIfPresent(String.self, forKey: .heading) ?? ""
        query = try c.decodeIfPresent(String.self, forKey: .query) ?? ""
    }
}

/// The portable, versioned envelope written by export and read by import.
/// Deliberately carries only presets — never the machine-specific vault path.
///
/// Versions: 1 = note tabs only; 2 = adds `kind` and `query` to each preset. Version 1 documents
/// still decode (their tabs become note tabs).
public struct PresetDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 2

    public var version: Int
    public var presets: [Preset]

    public init(version: Int = PresetDocument.currentVersion, presets: [Preset]) {
        self.version = version
        self.presets = presets
    }
}
