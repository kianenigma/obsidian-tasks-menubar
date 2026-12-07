import Foundation

/// One value from a note's YAML frontmatter, in the shapes Obsidian properties use.
public indirect enum FrontmatterValue: Equatable, Sendable, Encodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case list([FrontmatterValue])

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .number(let n): try container.encode(n)
        case .bool(let b): try container.encode(b)
        case .null: try container.encodeNil()
        case .list(let items): try container.encode(items)
        }
    }
}

/// Reads the YAML frontmatter at the top of a note (`---` … `---`).
///
/// Covers what Obsidian properties produce: `key: value` scalars (text, numbers, booleans, empty),
/// inline lists `key: [a, b]`, and block lists (`key:` then `  - item` lines). Nested maps and
/// multi-line strings are skipped rather than misread.
public enum Frontmatter {
    public static func parse(_ content: String) -> [String: FrontmatterValue] {
        var lines = content.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return [:] }
        lines.removeFirst()
        guard let end = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else { return [:] }

        var result: [String: FrontmatterValue] = [:]
        var listKey: String?
        var listItems: [FrontmatterValue] = []

        func flushList() {
            // No `- item` lines followed: it stays an empty property (`.null`).
            if let key = listKey, !listItems.isEmpty { result[key] = .list(listItems) }
            listKey = nil
            listItems = []
        }

        for raw in lines[..<end] {
            let line = raw.replacingOccurrences(of: "\r", with: "")
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            if listKey != nil, trimmed.hasPrefix("- ") || trimmed == "-" {
                listItems.append(scalar(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)))
                continue
            }
            // Indented lines that aren't list items belong to a nested map or a multi-line string.
            if line.first == " " || line.first == "\t" { continue }

            flushList()
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }

            if value.isEmpty {
                // Either an empty property or the start of a block list; decided by the next lines.
                listKey = key
                result[key] = .null
            } else if value.hasPrefix("["), value.hasSuffix("]") {
                let inner = value.dropFirst().dropLast()
                let items = inner.split(separator: ",").map { scalar(String($0).trimmingCharacters(in: .whitespaces)) }
                result[key] = .list(items)
            } else if value == "|" || value == ">" || value.hasPrefix("|") || value.hasPrefix(">") {
                continue // multi-line string: not used by queries, skip
            } else {
                result[key] = scalar(value)
            }
        }
        flushList()
        return result
    }

    private static func scalar(_ text: String) -> FrontmatterValue {
        var s = text
        if s.count >= 2, (s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("'") && s.hasSuffix("'")) {
            return .string(String(s.dropFirst().dropLast()))
        }
        // A ` #` starts a YAML comment (but a bare `#tag` value does not).
        if let hash = s.range(of: " #") { s = String(s[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces) }
        switch s.lowercased() {
        case "": return .null
        case "null", "~": return .null
        case "true": return .bool(true)
        case "false": return .bool(false)
        default: break
        }
        if let number = Double(s), !s.hasPrefix("+") { return .number(number) }
        return .string(s)
    }
}
