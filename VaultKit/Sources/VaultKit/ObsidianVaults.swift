import Foundation

/// A vault Obsidian knows about, from its own list in `obsidian.json`.
public struct ObsidianVault: Equatable, Sendable {
    /// Obsidian's id for the vault. `obsidian://` links accept it in place of the vault's name,
    /// and unlike the name it can't be ambiguous.
    public let id: String
    /// The vault's folder.
    public let path: String
}

/// Reads the list of vaults Obsidian has opened, so links into Obsidian name a vault Obsidian
/// actually has. The folder chosen in this app is not always one: it can be a subfolder of a vault,
/// or a copy Obsidian has never opened. Then a link built from the folder's name fails with
/// Obsidian's "vault not found" error.
public enum ObsidianVaults {
    /// `~/Library/Application Support/obsidian/obsidian.json`.
    public static var registryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/obsidian/obsidian.json")
    }

    /// Every vault in Obsidian's list; empty if Obsidian isn't installed or the file can't be read.
    public static func load(from url: URL = registryURL) -> [ObsidianVault] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return parse(data)
    }

    /// Parses `obsidian.json`: `{"vaults": {"<id>": {"path": "/…", "ts": …, "open": true}}}`.
    public static func parse(_ data: Data) -> [ObsidianVault] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let vaults = json["vaults"] as? [String: Any] else { return [] }
        return vaults.compactMap { id, value in
            guard let entry = value as? [String: Any], let path = entry["path"] as? String, !path.isEmpty else {
                return nil
            }
            return ObsidianVault(id: id, path: path)
        }
        .sorted { $0.path < $1.path }
    }

    /// The innermost vault in `vaults` that contains `url` (a note or folder), and `url`'s path
    /// inside it (`""` for the vault folder itself). Symlinks are resolved and case is ignored,
    /// like the default macOS file system.
    public static func locate(_ url: URL, in vaults: [ObsidianVault]) -> (vault: ObsidianVault, path: String)? {
        let target = normalized(url.path)
        var best: (vault: ObsidianVault, path: String, depth: Int)?
        for vault in vaults {
            let root = normalized(vault.path)
            let relative: String
            if target.lowercased() == root.lowercased() {
                relative = ""
            } else if target.lowercased().hasPrefix(root.lowercased() + "/") {
                relative = String(target.dropFirst(root.count + 1))
            } else {
                continue
            }
            if best == nil || root.count > best!.depth {
                best = (vault, relative, root.count)
            }
        }
        return best.map { ($0.vault, $0.path) }
    }

    private static func normalized(_ path: String) -> String {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
        return resolved.count > 1 && resolved.hasSuffix("/") ? String(resolved.dropLast()) : resolved
    }
}
