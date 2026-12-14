import Foundation

public enum TaskParser {
    /// Parse a single line of markdown into a `TaskItem`. Returns nil if the line is not a task list item.
    ///
    /// Recognized format: `[-*+] \[([ xX])\] <body>` followed by Tasks-plugin emoji tokens in any order.
    public static func parse(line: String) -> TaskItem? {
        guard let marker = matchMarker(line) else { return nil }
        var body = String(line[marker.bodyStart...])
        var item = TaskItem(description: "", statusSymbol: marker.statusSymbol)
        extractTokens(into: &item, body: &body)
        extractTags(into: &item, body: &body)
        item.description = body.trimmingCharacters(in: .whitespaces)
        return item
    }

    /// The text after a task line's checkbox (what the Tasks plugin calls its body), or nil when
    /// the line isn't a task line.
    static func body(of line: String) -> Substring? {
        matchMarker(line).map { line[$0.bodyStart...] }
    }

    private struct MarkerMatch {
        let statusSymbol: String
        let bodyStart: String.Index
    }

    /// Matches `<marker> [<status>] ` like the Tasks plugin's `taskRegex`: optional indentation and
    /// `>` (a task in a blockquote or callout), a `-`, `*`, `+`, `1.` or `1)` list marker, one or
    /// more spaces, then the checkbox. `<status>` is any single character: Obsidian Tasks treats
    /// it freely (` `, `x`, `/`, `-`, custom letters).
    /// The required space after `]` is what keeps this from matching markdown links like `- [text](url)`.
    private static func matchMarker(_ line: String) -> MarkerMatch? {
        var idx = line.startIndex
        while idx < line.endIndex, line[idx].isWhitespace || line[idx] == ">" { idx = line.index(after: idx) }
        guard idx < line.endIndex else { return nil }
        if "-*+".contains(line[idx]) {
            idx = line.index(after: idx)
        } else {
            let digitsStart = idx
            while idx < line.endIndex, line[idx].isASCII, line[idx].isNumber { idx = line.index(after: idx) }
            guard idx > digitsStart, idx < line.endIndex, line[idx] == "." || line[idx] == ")" else { return nil }
            idx = line.index(after: idx)
        }
        guard idx < line.endIndex, line[idx] == " " else { return nil }
        while idx < line.endIndex, line[idx] == " " { idx = line.index(after: idx) }
        guard idx < line.endIndex, line[idx] == "[" else { return nil }
        idx = line.index(after: idx)
        guard idx < line.endIndex else { return nil }
        let mark = line[idx]
        guard mark != "]" else { return nil } // reject empty `[]`
        idx = line.index(after: idx)
        guard idx < line.endIndex, line[idx] == "]" else { return nil }
        idx = line.index(after: idx)
        guard idx < line.endIndex, line[idx] == " " else { return nil }
        idx = line.index(after: idx)
        return MarkerMatch(statusSymbol: String(mark), bodyStart: idx)
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let priorityEmojis: [String: TaskPriority] = [
        "🔺": .highest, "⏫": .high, "🔼": .medium, "🔽": .low, "⏬": .lowest
    ]

    /// Walks the body, consuming any recognized emoji token (and its argument) and removing it from the body.
    private static func extractTokens(into item: inout TaskItem, body: inout String) {
        // Repeatedly scan the body for the leftmost recognized emoji until none remain.
        while let match = nextTokenMatch(in: body) {
            body.removeSubrange(match.range)
            apply(token: match.token, value: match.value, to: &item)
        }
    }

    private struct TokenMatch {
        let range: Range<String.Index>
        let token: String
        let value: String?
    }

    private static func nextTokenMatch(in body: String) -> TokenMatch? {
        // Collect all known emoji "anchor" tokens and find the leftmost occurrence.
        let allTokens: [String] = Array(priorityEmojis.keys) + [
            TaskEmoji.due, TaskEmoji.scheduled, TaskEmoji.start,
            TaskEmoji.done, TaskEmoji.created, TaskEmoji.recurrence
        ]

        var earliest: (token: String, start: String.Index)? = nil
        for token in allTokens {
            guard let range = body.range(of: token) else { continue }
            if earliest == nil || range.lowerBound < earliest!.start {
                earliest = (token, range.lowerBound)
            }
        }
        guard let hit = earliest else { return nil }

        let tokenEnd = body.index(hit.start, offsetBy: hit.token.count)
        var rangeEnd = tokenEnd
        var value: String? = nil

        if priorityEmojis[hit.token] != nil {
            // No argument. Optionally consume one trailing space.
            if rangeEnd < body.endIndex, body[rangeEnd] == " " {
                rangeEnd = body.index(after: rangeEnd)
            }
        } else if hit.token == TaskEmoji.recurrence {
            // Recurrence value is free-form text until the next recognized emoji or EOL.
            let tail = String(body[tokenEnd...])
            let valueEndOffset = nextRecognizedEmojiOffset(in: tail) ?? tail.count
            let valueRange = tokenEnd..<body.index(tokenEnd, offsetBy: valueEndOffset)
            value = body[valueRange].trimmingCharacters(in: .whitespaces)
            rangeEnd = valueRange.upperBound
        } else {
            // Date argument YYYY-MM-DD; optional leading space.
            var dateStart = tokenEnd
            if dateStart < body.endIndex, body[dateStart] == " " {
                dateStart = body.index(after: dateStart)
            }
            let remaining = body.distance(from: dateStart, to: body.endIndex)
            guard remaining >= 10 else { return nil }
            let dateEnd = body.index(dateStart, offsetBy: 10)
            let candidate = String(body[dateStart..<dateEnd])
            if dateFormatter.date(from: candidate) != nil {
                value = candidate
                rangeEnd = dateEnd
                if rangeEnd < body.endIndex, body[rangeEnd] == " " {
                    rangeEnd = body.index(after: rangeEnd)
                }
            } else {
                // Malformed date — leave the emoji alone but advance past it so we don't loop.
                return TokenMatch(range: hit.start..<tokenEnd, token: hit.token, value: nil)
            }
        }

        return TokenMatch(range: hit.start..<rangeEnd, token: hit.token, value: value)
    }

    private static func nextRecognizedEmojiOffset(in body: String) -> Int? {
        let allTokens: [String] = Array(priorityEmojis.keys) + [
            TaskEmoji.due, TaskEmoji.scheduled, TaskEmoji.start,
            TaskEmoji.done, TaskEmoji.created, TaskEmoji.recurrence
        ]
        var best: Int? = nil
        for token in allTokens {
            guard let range = body.range(of: token) else { continue }
            let offset = body.distance(from: body.startIndex, to: range.lowerBound)
            if best == nil || offset < best! { best = offset }
        }
        return best
    }

    private static func apply(token: String, value: String?, to item: inout TaskItem) {
        if let priority = priorityEmojis[token] {
            item.priority = priority
            return
        }
        guard let value else { return }
        switch token {
        case TaskEmoji.due:        item.dueDate = dateFormatter.date(from: value)
        case TaskEmoji.scheduled:  item.scheduledDate = dateFormatter.date(from: value)
        case TaskEmoji.start:      item.startDate = dateFormatter.date(from: value)
        case TaskEmoji.done:       item.doneDate = dateFormatter.date(from: value)
        case TaskEmoji.created:    item.createdDate = dateFormatter.date(from: value)
        case TaskEmoji.recurrence: item.recurrence = value
        default: break
        }
    }

    private static func extractTags(into item: inout TaskItem, body: inout String) {
        // #tag — letters/digits/underscore/hyphen/slash. Obsidian allows nested with `/`.
        var tags: [String] = []
        var result = ""
        var i = body.startIndex
        while i < body.endIndex {
            if body[i] == "#" {
                let tagStart = body.index(after: i)
                var tagEnd = tagStart
                while tagEnd < body.endIndex, isTagChar(body[tagEnd]) {
                    tagEnd = body.index(after: tagEnd)
                }
                if tagEnd > tagStart {
                    tags.append(String(body[tagStart..<tagEnd]))
                    i = tagEnd
                    continue
                }
            }
            result.append(body[i])
            i = body.index(after: i)
        }
        item.tags = tags
        // Collapse runs of whitespace introduced by tag removal.
        body = result.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
    }

    static func isTagChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_" || c == "-" || c == "/"
    }
}
