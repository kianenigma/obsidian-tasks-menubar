import Foundation

/// How the Obsidian Tasks plugin shows up in a vault.
/// `enabled` is authoritative — it's the exact list Obsidian uses to decide what to load.
/// `installed` means the plugin's files are present but it is turned off (so its queries won't
/// render in Obsidian). `absent` means no trace of it.
public enum TasksPluginPresence: String, Codable, Sendable {
    case enabled
    case installed
    case absent
}

public struct VaultValidationResult: Equatable, Sendable {
    public let isVault: Bool
    public let tasksPlugin: TasksPluginPresence
    /// Human-readable rejection reason when `isVault` is false.
    public let rejectionReason: String?

    /// Back-compat convenience: true only when the plugin is actually enabled.
    public var hasTasksPlugin: Bool { tasksPlugin == .enabled }
}

public enum VaultValidator {
    private static let tasksPluginID = "obsidian-tasks-plugin"

    /// Inspects a folder URL and returns whether it looks like an Obsidian vault.
    /// An Obsidian vault contains a `.obsidian/` subdirectory.
    public static func validate(folder url: URL) -> VaultValidationResult {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return .init(isVault: false, tasksPlugin: .absent, rejectionReason: "Selected path is not a folder.")
        }

        let obsidianDir = url.appendingPathComponent(".obsidian", isDirectory: true)
        var obsidianIsDir: ObjCBool = false
        guard fm.fileExists(atPath: obsidianDir.path, isDirectory: &obsidianIsDir), obsidianIsDir.boolValue else {
            return .init(isVault: false, tasksPlugin: .absent, rejectionReason: "No .obsidian/ folder — this isn't an Obsidian vault.")
        }

        return .init(isVault: true, tasksPlugin: detectTasksPlugin(in: obsidianDir), rejectionReason: nil)
    }

    private static func detectTasksPlugin(in obsidianDir: URL) -> TasksPluginPresence {
        // Authoritative: `community-plugins.json` is Obsidian's list of *enabled* community plugins.
        let communityList = obsidianDir.appendingPathComponent("community-plugins.json")
        if let data = try? Data(contentsOf: communityList),
           let enabled = try? JSONSerialization.jsonObject(with: data) as? [String],
           enabled.contains(tasksPluginID) {
            return .enabled
        }

        // Weaker signal: the plugin's files exist but it isn't enabled (so its queries don't render).
        let pluginDir = obsidianDir.appendingPathComponent("plugins/\(tasksPluginID)", isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: pluginDir.path, isDirectory: &isDir), isDir.boolValue {
            return .installed
        }

        return .absent
    }
}
