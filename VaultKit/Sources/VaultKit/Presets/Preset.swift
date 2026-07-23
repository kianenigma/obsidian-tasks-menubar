import Foundation

/// One tab in the menu-bar app: a named view over a single file + optional heading.
/// A value type shared across platforms; the UI layers own presentation, this owns identity.
public struct Preset: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    /// User-facing tab label.
    public var name: String
    /// Vault-relative markdown file, e.g. `Dashboard.md`.
    public var file: String
    /// Restrict the list to this heading; `""` means the whole file.
    public var heading: String

    public init(id: UUID = UUID(), name: String, file: String, heading: String = "") {
        self.id = id
        self.name = name
        self.file = file
        self.heading = heading
    }

    /// A readable tab label derived from a file/heading when the user hasn't named one.
    public static func defaultName(file: String, heading: String) -> String {
        let base = ((file as NSString).lastPathComponent as NSString).deletingPathExtension
        let stem = base.isEmpty ? "Untitled" : base
        return heading.isEmpty ? stem : "\(stem) › \(heading)"
    }
}

/// The portable, versioned envelope written by export and read by import.
/// Deliberately carries only presets — never the machine-specific vault path.
public struct PresetDocument: Codable, Equatable, Sendable {
    public var version: Int
    public var presets: [Preset]

    public init(version: Int = 1, presets: [Preset]) {
        self.version = version
        self.presets = presets
    }
}
