import Foundation

public enum DeeplinkURL {
    public static let scheme = "obsidian-sidecar"

    /// `obsidian-sidecar://compose?vault=<uuid>&file=<percent-encoded>&heading=<percent-encoded>`
    public static func compose(vaultID: UUID, relativePath: String, heading: String?) -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = "compose"
        var items = [
            URLQueryItem(name: "vault", value: vaultID.uuidString),
            URLQueryItem(name: "file", value: relativePath)
        ]
        if let heading, !heading.isEmpty {
            items.append(URLQueryItem(name: "heading", value: heading))
        }
        comps.queryItems = items
        return comps.url!
    }
}
