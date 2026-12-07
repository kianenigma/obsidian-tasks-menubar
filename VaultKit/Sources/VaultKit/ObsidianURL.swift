import Foundation

/// Builds `obsidian://` deep links into the Obsidian app.
///
/// Obsidian identifies a vault by its **folder name** (the last path component of the
/// vault root). The core URI scheme can open a vault or a specific note, but it has **no**
/// parameter for jumping to a heading — that requires the third-party Advanced URI plugin. We therefore
/// open the note and ignore the heading at the core level; callers that want heading support can opt into
/// `advancedURI(...)`.
public enum ObsidianURL {
    /// `obsidian://open?vault=<name>` — opens the vault (its most recently used note).
    public static func openVault(named vaultName: String) -> URL {
        var comps = URLComponents()
        comps.scheme = "obsidian"
        comps.host = "open"
        comps.queryItems = [URLQueryItem(name: "vault", value: vaultName)]
        return comps.url!
    }

    /// `obsidian://open?vault=<name>&file=<path>` — opens a specific note. We pass the exact
    /// vault-relative path (extension included); Obsidian resolves it by path. `heading` is accepted
    /// for API symmetry but the core scheme cannot honor it (see `advancedURI`).
    public static func open(vaultName: String, file: String, heading: String? = nil) -> URL {
        var comps = URLComponents()
        comps.scheme = "obsidian"
        comps.host = "open"
        comps.queryItems = [
            URLQueryItem(name: "vault", value: vaultName),
            URLQueryItem(name: "file", value: file)
        ]
        return comps.url!
    }

    /// Opens a note in a vault from Obsidian's own list, naming it by id so the link can't land in
    /// another vault with the same name. `file` is the note's path inside that vault.
    public static func open(vault: ObsidianVault, file: String) -> URL {
        open(vaultName: vault.id, file: file)
    }

    /// `obsidian://adv-uri?vault=<name>&filepath=<path>&heading=<heading>` — requires the Advanced URI
    /// community plugin, but is the only way to land on a specific heading.
    public static func advancedURI(vaultName: String, file: String, heading: String?) -> URL {
        var comps = URLComponents()
        comps.scheme = "obsidian"
        comps.host = "adv-uri"
        var items = [
            URLQueryItem(name: "vault", value: vaultName),
            URLQueryItem(name: "filepath", value: file)
        ]
        if let heading, !heading.isEmpty {
            items.append(URLQueryItem(name: "heading", value: heading))
        }
        comps.queryItems = items
        return comps.url!
    }
}
