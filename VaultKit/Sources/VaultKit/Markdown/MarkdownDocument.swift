import Foundation

/// Pure-string operations over a markdown document. No external parser — we only need
/// heading-aware section boundaries and task-line manipulation. Preserves untouched lines verbatim.
public struct MarkdownDocument: Equatable, Sendable {
    public var lines: [String]

    public init(content: String) {
        // Preserve a trailing-newline distinction: if the file ends with "\n", the split produces an empty last element.
        // We round-trip that by re-joining with "\n" later.
        self.lines = content.components(separatedBy: "\n")
    }

    public func renderedContent() -> String { lines.joined(separator: "\n") }

    public struct Heading: Equatable, Sendable {
        public let lineNumber: Int   // 0-based
        public let level: Int        // 1...6
        public let text: String      // heading text without the leading #s
    }

    /// All ATX-style headings in the document. (Setext headings — `===`/`---` underlines — are not supported in MVP.)
    /// Lines inside fenced code blocks (```` ``` ````/`~~~`) are ignored — a `#`-prefixed line inside a
    /// ```` ```tasks ````/```` ```dataview ```` block is content, not a heading.
    public func headings() -> [Heading] {
        let fenced = fencedLineFlags()
        var result: [Heading] = []
        for (i, line) in lines.enumerated() {
            if fenced[i] { continue }
            if let h = parseHeading(line) {
                result.append(Heading(lineNumber: i, level: h.level, text: h.text))
            }
        }
        return result
    }

    /// Returns the line range `[start, end)` (0-based) of the body under the given heading.
    /// Body ends at the next heading of equal-or-higher level, or EOF.
    /// Returns nil if no matching heading is found. Headings inside fenced code blocks are ignored.
    public func bodyRange(underHeading headingText: String) -> Range<Int>? {
        let target = headingText.trimmingCharacters(in: .whitespaces)
        let fenced = fencedLineFlags()
        var headingIndex: Int? = nil
        var headingLevel = 0
        for (i, line) in lines.enumerated() {
            guard !fenced[i], let h = parseHeading(line) else { continue }
            if h.text == target {
                headingIndex = i
                headingLevel = h.level
                break
            }
        }
        guard let start = headingIndex else { return nil }

        let bodyStart = start + 1
        var bodyEnd = lines.count
        for i in bodyStart..<lines.count {
            if fenced[i] { continue }
            if let h = parseHeading(lines[i]), h.level <= headingLevel {
                bodyEnd = i
                break
            }
        }
        return bodyStart..<bodyEnd
    }

    /// Insert a fully-rendered task line at the *top*: right after the given heading line, or — when
    /// `underHeading` is nil — at the top of the file (after any YAML frontmatter block). Creates the
    /// heading at EOF if it's missing. Returns the resulting line number.
    @discardableResult
    public mutating func prependTaskLine(_ line: String, underHeading: String?) -> Int {
        // Strip any newlines the caller accidentally included.
        let cleanLine = line.replacingOccurrences(of: "\n", with: " ")

        if let heading = underHeading {
            guard let range = bodyRange(underHeading: heading) else {
                // Heading missing — create it at EOF, then insert underneath.
                appendHeadingAtEnd(heading)
                return prependTaskLine(cleanLine, underHeading: heading)
            }
            // Top of the section = the first line after the heading.
            let insertAt = range.lowerBound
            lines.insert(cleanLine, at: insertAt)
            return insertAt
        } else {
            let insertAt = topContentIndex()
            lines.insert(cleanLine, at: insertAt)
            return insertAt
        }
    }

    /// Index of the first line below a leading YAML frontmatter block (`---` … `---`), else 0.
    private func topContentIndex() -> Int {
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return 0 }
        for i in 1..<lines.count where lines[i].trimmingCharacters(in: .whitespaces) == "---" {
            return i + 1
        }
        return 0 // unterminated frontmatter — treat as none
    }

    /// Tasks parsed from the body under the given heading. If `heading` is nil, scans the whole file.
    public func tasks(underHeading heading: String?) -> [LocatedTask] {
        let range: Range<Int>
        if let h = heading {
            guard let r = bodyRange(underHeading: h) else { return [] }
            range = r
        } else {
            range = 0..<lines.count
        }
        let fenced = fencedLineFlags()
        var result: [LocatedTask] = []
        for i in range where !fenced[i] {
            if let item = TaskParser.parse(line: lines[i]) {
                result.append(LocatedTask(lineNumber: i, task: item))
            }
        }
        return result
    }

    // MARK: - Private helpers

    /// Per-line flag: true when the line lies inside a fenced code block, *including* the opening and
    /// closing fence delimiter lines themselves. Supports ```` ``` ```` and `~~~` fences (optionally
    /// indented up to 3 spaces, with an info string like `tasks`/`dataview`/`base` after the fence).
    /// A closing fence must use the same character and be at least as long as the opener.
    /// Every inline `#tag` in the note body, in order, like Obsidian's metadata cache records them:
    /// skips frontmatter, fenced code, inline code and headings' leading `#`s; a tag needs a
    /// non-digit character (`#123` is not a tag).
    func inlineTags() -> [String] {
        let fenced = fencedLineFlags()
        let bodyStart = frontmatterEndIndex()
        var tags: [String] = []
        for (i, line) in lines.enumerated() where i >= bodyStart && !fenced[i] {
            // Drop inline code spans so `#not-a-tag` inside backticks is ignored.
            let text = line.replacingOccurrences(of: "`[^`]*`", with: " ", options: .regularExpression)
            var previous: Character = " "
            var index = text.startIndex
            while index < text.endIndex {
                let c = text[index]
                if c == "#", previous.isWhitespace {
                    var end = text.index(after: index)
                    while end < text.endIndex, TaskParser.isTagChar(text[end]) { end = text.index(after: end) }
                    let name = text[text.index(after: index)..<end]
                    if !name.isEmpty, name.contains(where: { !$0.isNumber }) {
                        tags.append("#" + name)
                        previous = text[text.index(before: end)]
                        index = end
                        continue
                    }
                }
                previous = c
                index = text.index(after: index)
            }
        }
        return tags
    }

    /// Index of the first line after a leading frontmatter block, else 0.
    func frontmatterEndIndex() -> Int { topContentIndex() }

    func fencedLineFlags() -> [Bool] {
        var flags = [Bool](repeating: false, count: lines.count)
        for block in fencedBlocks() {
            for i in block.lines { flags[i] = true }
        }
        return flags
    }

    /// A fenced code block: its lines (delimiters included), the opening fence's info string
    /// (`tasks`, `dataview`, …) and the text between the fences.
    struct FencedBlock {
        let lines: ClosedRange<Int>
        let info: String
        let body: [String]
    }

    /// Every fenced code block, including blocks inside blockquotes and callouts
    /// (`> ```tasks`), whose body lines lose their `>` markers. A block in a quote ends with its
    /// closing fence or when the quote ends; an unclosed block runs to the end of the note.
    func fencedBlocks() -> [FencedBlock] {
        var blocks: [FencedBlock] = []
        var open: (start: Int, char: Character, count: Int, info: String, depth: Int, body: [String])?
        for (i, line) in lines.enumerated() {
            if let block = open {
                let (depth, content) = Self.unquoted(line, upTo: block.depth)
                if depth < block.depth {
                    // The quote holding the block ended, and the block with it.
                    blocks.append(FencedBlock(lines: block.start...(i - 1), info: block.info, body: block.body))
                    open = nil
                } else {
                    if let fence = fenceDelimiter(content), fence.char == block.char, fence.count >= block.count {
                        blocks.append(FencedBlock(lines: block.start...i, info: block.info, body: block.body))
                        open = nil
                    } else {
                        open?.body.append(content)
                    }
                    continue
                }
            }
            let (depth, content) = Self.unquoted(line)
            if let fence = fenceDelimiter(content) {
                open = (i, fence.char, fence.count, fence.info, depth, [])
            }
        }
        if let block = open {
            blocks.append(FencedBlock(lines: block.start...(lines.count - 1), info: block.info, body: block.body))
        }
        return blocks
    }

    /// If the line is a code-fence delimiter, returns its fence character, run length, and info string
    /// (the text after the backticks, e.g. `tasks` in ```` ```tasks ````).
    private func fenceDelimiter(_ line: String) -> (char: Character, count: Int, info: String)? {
        var idx = line.startIndex
        var indent = 0
        while idx < line.endIndex, line[idx] == " ", indent < 3 {
            indent += 1
            idx = line.index(after: idx)
        }
        guard idx < line.endIndex, line[idx] == "`" || line[idx] == "~" else { return nil }
        let fenceChar = line[idx]
        var count = 0
        while idx < line.endIndex, line[idx] == fenceChar {
            count += 1
            idx = line.index(after: idx)
        }
        guard count >= 3 else { return nil }
        // Backtick fences cannot contain backticks in their info string; tildes are unrestricted.
        if fenceChar == "`", line[idx...].contains("`") { return nil }
        let info = String(line[idx...]).trimmingCharacters(in: .whitespaces)
        return (fenceChar, count, info)
    }

    private struct HeadingParse { let level: Int; let text: String }

    private func parseHeading(_ line: String) -> HeadingParse? {
        var idx = line.startIndex
        while idx < line.endIndex, line[idx] == " " { idx = line.index(after: idx) }
        var level = 0
        while idx < line.endIndex, line[idx] == "#", level < 6 {
            level += 1
            idx = line.index(after: idx)
        }
        guard level > 0 else { return nil }
        guard idx < line.endIndex, line[idx] == " " else { return nil }
        let text = String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
        return HeadingParse(level: level, text: text)
    }

    private mutating func appendHeadingAtEnd(_ heading: String) {
        stripTrailingEmptyLines()
        if !lines.isEmpty { lines.append("") }
        lines.append("## \(heading)")
        lines.append("")
    }

    private mutating func stripTrailingEmptyLines() {
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }
    }
}

public extension MarkdownDocument {
    func indexedTasks() -> [(task: TaskItem, heading: String?, lineNumber: Int, line: String, nestingLevel: Int)] {
        let fenced = fencedLineFlags()
        let levels = listNestingLevels()
        var currentHeading: String?
        var out: [(task: TaskItem, heading: String?, lineNumber: Int, line: String, nestingLevel: Int)] = []
        for (i, line) in lines.enumerated() {
            if fenced[i] { continue }
            if let h = parseHeading(line) {
                currentHeading = h.text
                continue
            }
            if let item = TaskParser.parse(line: line) {
                out.append((task: item, heading: currentHeading, lineNumber: i, line: line, nestingLevel: levels[i] ?? 0))
            }
        }
        return out
    }

    /// For each line, how deeply its list item is nested (0 = top level), or nil when the line
    /// isn't a list item. A list item is nested under the closest list item above it that is
    /// indented less (a tab counts as 4 spaces), so a subtask under a plain bullet counts as
    /// nested too. Blank lines and indented continuation text don't end a list; an unindented
    /// paragraph, a heading or a code block does. Inside a blockquote or callout (`> - [ ] …`)
    /// nesting is measured after the `>` markers; moving into or out of a quote starts over.
    func listNestingLevels() -> [Int?] {
        let fenced = fencedLineFlags()
        var levels = [Int?](repeating: nil, count: lines.count)
        var open: [Int] = []   // indents of the list items that enclose the current line
        var openQuoteDepth = 0
        for (i, fullLine) in lines.enumerated() {
            if fenced[i] {
                if Self.indentWidth(of: fullLine) == 0 { open = [] }
                continue
            }
            let (quoteDepth, line) = Self.unquoted(fullLine)
            guard !line.allSatisfy(\.isWhitespace) else { continue }
            if quoteDepth != openQuoteDepth {
                open = []
                openQuoteDepth = quoteDepth
            }
            let indent = Self.indentWidth(of: line)
            if Self.isListItem(line) {
                while let last = open.last, last >= indent { open.removeLast() }
                levels[i] = open.count
                open.append(indent)
            } else if indent == 0 || parseHeading(line) != nil {
                open = []
            }
        }
        return levels
    }
}

extension MarkdownDocument {
    /// How many blockquote markers (`>`, as in a callout) start the line, and the rest of it.
    /// With `limit`, strips at most that many markers (deeper ones stay in `rest`).
    static func unquoted(_ line: String, upTo limit: Int = .max) -> (depth: Int, rest: String) {
        var rest = Substring(line)
        var depth = 0
        while depth < limit {
            let afterIndent = rest.drop { $0 == " " }
            guard rest.count - afterIndent.count <= 3, afterIndent.first == ">" else { break }
            rest = afterIndent.dropFirst()
            if rest.first == " " { rest = rest.dropFirst() }
            depth += 1
        }
        return (depth, String(rest))
    }

    static func indentWidth(of line: String) -> Int {
        var width = 0
        for c in line {
            if c == " " { width += 1 } else if c == "\t" { width += 4 } else { break }
        }
        return width
    }

    /// `- `, `* `, `+ `, `1. ` or `1) ` after optional indentation.
    static func isListItem(_ line: String) -> Bool {
        let trimmed = line.drop { $0 == " " || $0 == "\t" }
        guard let first = trimmed.first else { return false }
        if "-*+".contains(first) {
            let rest = trimmed.dropFirst()
            return rest.isEmpty || rest.first == " " || rest.first == "\t"
        }
        let digits = trimmed.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9 else { return false }
        let rest = trimmed.dropFirst(digits.count)
        guard let marker = rest.first, marker == "." || marker == ")" else { return false }
        let after = rest.dropFirst()
        return after.isEmpty || after.first == " " || after.first == "\t"
    }
}

public extension MarkdownDocument {

    func taskQueryBlocks() -> [(heading: String?, query: String)] {
        let blocks = fencedBlocks()
        var blockStarting: [Int: FencedBlock] = [:]
        for block in blocks { blockStarting[block.lines.lowerBound] = block }
        var out: [(heading: String?, query: String)] = []
        var currentHeading: String?
        var i = 0
        while i < lines.count {
            if let block = blockStarting[i] {
                if block.info.lowercased() == "tasks" {
                    out.append((heading: currentHeading, query: block.body.joined(separator: "\n")))
                }
                i = block.lines.upperBound + 1
                continue
            }
            if let h = parseHeading(lines[i]) { currentHeading = h.text }
            i += 1
        }
        return out
    }
}
