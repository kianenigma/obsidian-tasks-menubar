import XCTest
@testable import VaultKit

final class TaskParserTests: XCTestCase {
    func testRejectsNonTaskLines() {
        XCTAssertNil(TaskParser.parse(line: "Just a paragraph"))
        XCTAssertNil(TaskParser.parse(line: "# Heading"))
        XCTAssertNil(TaskParser.parse(line: "- not a checkbox"))
        XCTAssertNil(TaskParser.parse(line: ""))
    }

    /// Issue #49: like the Tasks plugin's `taskRegex`, tasks in numbered lists and in blockquotes
    /// or callouts are tasks too.
    func testNumberedListAndQuotedTasks() {
        XCTAssertEqual(TaskParser.parse(line: "1. [ ] Do first step")?.description, "Do first step")
        XCTAssertEqual(TaskParser.parse(line: "12) [x] Done step")?.isDone, true)
        XCTAssertEqual(TaskParser.parse(line: "    3. [ ] Nested numbered")?.description, "Nested numbered")
        XCTAssertEqual(TaskParser.parse(line: "> - [ ] In a quote")?.description, "In a quote")
        XCTAssertEqual(TaskParser.parse(line: ">- [ ] Quote without space")?.description, "Quote without space")
        XCTAssertEqual(TaskParser.parse(line: "> > 1. [/] Nested quote")?.statusSymbol, "/")
        XCTAssertEqual(TaskParser.parse(line: ">     - [ ] Subtask in a callout ⏫")?.priority, .high)
        XCTAssertEqual(TaskParser.parse(line: "-   [ ] Extra spaces after the marker")?.description, "Extra spaces after the marker")
    }

    func testRejectsLinesThatAreNotTasksForThePluginEither() {
        XCTAssertNil(TaskParser.parse(line: "1.[ ] no space after the number"))
        XCTAssertNil(TaskParser.parse(line: "a. [ ] letter marker"))
        XCTAssertNil(TaskParser.parse(line: "-[ ] no space after the dash"))
        XCTAssertNil(TaskParser.parse(line: "> plain quote"))
        XCTAssertNil(TaskParser.parse(line: "> [!todo] Callout title"))
        XCTAssertNil(TaskParser.parse(line: "1. plain numbered item"))
    }

    func testPlainOpenAndDoneTasks() {
        let open = TaskParser.parse(line: "- [ ] Buy milk")
        XCTAssertEqual(open?.description, "Buy milk")
        XCTAssertEqual(open?.isDone, false)

        let done = TaskParser.parse(line: "- [x] Buy milk")
        XCTAssertEqual(done?.isDone, true)

        // The Tasks plugin's default statuses don't include `X`: it's an unknown status, to do (#50).
        let upper = TaskParser.parse(line: "- [X] Buy milk")
        XCTAssertEqual(upper?.isDone, false)
        XCTAssertEqual(upper?.isActionable, true)
    }

    func testStatusFollowsTheCheckbox() {
        XCTAssertEqual(TaskParser.parse(line: "- [ ] a")?.status, .todo)
        XCTAssertEqual(TaskParser.parse(line: "- [/] a")?.status, .inProgress)
        XCTAssertEqual(TaskParser.parse(line: "- [x] a")?.status, .done)
        XCTAssertEqual(TaskParser.parse(line: "- [X] a")?.status, .todo, "unknown to the plugin's default statuses (#50)")
        XCTAssertEqual(TaskParser.parse(line: "- [-] a")?.status, .cancelled)
        XCTAssertEqual(TaskParser.parse(line: "- [?] a")?.status, .todo, "custom symbols count as to do, like the plugin's default")
    }

    func testAllListMarkers() {
        XCTAssertEqual(TaskParser.parse(line: "- [ ] dash")?.description, "dash")
        XCTAssertEqual(TaskParser.parse(line: "* [ ] star")?.description, "star")
        XCTAssertEqual(TaskParser.parse(line: "+ [ ] plus")?.description, "plus")
    }

    func testPriorityEmoji() {
        XCTAssertEqual(TaskParser.parse(line: "- [ ] Urgent thing ⏫")?.priority, .high)
        XCTAssertEqual(TaskParser.parse(line: "- [ ] Top 🔺")?.priority, .highest)
        XCTAssertEqual(TaskParser.parse(line: "- [ ] Mid 🔼")?.priority, .medium)
        XCTAssertEqual(TaskParser.parse(line: "- [ ] Low 🔽")?.priority, .low)
        XCTAssertEqual(TaskParser.parse(line: "- [ ] Bottom ⏬")?.priority, .lowest)
    }

    func testDueDateExtraction() {
        let t = TaskParser.parse(line: "- [ ] Submit report 📅 2026-06-01")
        XCTAssertEqual(t?.description, "Submit report")
        XCTAssertEqual(t?.dueDate, isoDate("2026-06-01"))
    }

    func testAllDateFields() {
        let line = "- [x] Finish project ➕ 2026-01-01 🛫 2026-02-01 ⏳ 2026-03-01 📅 2026-04-01 ✅ 2026-05-01"
        let t = TaskParser.parse(line: line)
        XCTAssertEqual(t?.description, "Finish project")
        XCTAssertEqual(t?.createdDate, isoDate("2026-01-01"))
        XCTAssertEqual(t?.startDate, isoDate("2026-02-01"))
        XCTAssertEqual(t?.scheduledDate, isoDate("2026-03-01"))
        XCTAssertEqual(t?.dueDate, isoDate("2026-04-01"))
        XCTAssertEqual(t?.doneDate, isoDate("2026-05-01"))
    }

    func testRecurrenceTokenRunsUntilNextEmoji() {
        let t = TaskParser.parse(line: "- [ ] Water plants 🔁 every week 📅 2026-05-30")
        XCTAssertEqual(t?.description, "Water plants")
        XCTAssertEqual(t?.recurrence, "every week")
        XCTAssertEqual(t?.dueDate, isoDate("2026-05-30"))
    }

    func testTagsExtractedInline() {
        let t = TaskParser.parse(line: "- [ ] Review PR #work #urgent 📅 2026-05-30")
        XCTAssertEqual(t?.description, "Review PR")
        XCTAssertEqual(t?.tags.sorted(), ["urgent", "work"])
        XCTAssertEqual(t?.dueDate, isoDate("2026-05-30"))
    }

    func testNestedTagWithSlash() {
        let t = TaskParser.parse(line: "- [ ] Stuff #work/inbox")
        XCTAssertEqual(t?.tags, ["work/inbox"])
    }

    func testTokensInArbitraryOrder() {
        let t = TaskParser.parse(line: "- [ ] Thing 📅 2026-05-30 ⏫ #x")
        XCTAssertEqual(t?.description, "Thing")
        XCTAssertEqual(t?.dueDate, isoDate("2026-05-30"))
        XCTAssertEqual(t?.priority, .high)
        XCTAssertEqual(t?.tags, ["x"])
    }

    func testLeadingIndentationAllowed() {
        let t = TaskParser.parse(line: "    - [ ] Indented item ⏫")
        XCTAssertEqual(t?.description, "Indented item")
        XCTAssertEqual(t?.priority, .high)
    }

    func testCustomStatusSymbols() {
        let inProgress = TaskParser.parse(line: "- [/] Building feature")
        XCTAssertEqual(inProgress?.description, "Building feature")
        XCTAssertEqual(inProgress?.isDone, false)
        XCTAssertEqual(inProgress?.statusSymbol, "/")
        XCTAssertEqual(inProgress?.isActionable, true)

        let cancelled = TaskParser.parse(line: "- [-] Abandoned idea")
        XCTAssertEqual(cancelled?.isDone, false)
        XCTAssertEqual(cancelled?.isCancelled, true)
        XCTAssertEqual(cancelled?.isActionable, false)

        let custom = TaskParser.parse(line: "- [b] Bookmarked")
        XCTAssertEqual(custom?.statusSymbol, "b")
        XCTAssertEqual(custom?.isActionable, true)
    }

    func testRejectsEmptyOrMalformedCheckbox() {
        XCTAssertNil(TaskParser.parse(line: "- [] no status char"))   // empty brackets
        XCTAssertNil(TaskParser.parse(line: "- [x]no space after bracket"))
        XCTAssertNil(TaskParser.parse(line: "- [link](https://example.com)")) // markdown link, not a task
    }

    func testStatusSymbolRoundTrips() {
        for line in ["- [/] In progress", "- [-] Cancelled", "- [b] Custom"] {
            guard let parsed = TaskParser.parse(line: line) else { XCTFail("parse \(line)"); continue }
            XCTAssertEqual(TaskRenderer.render(parsed), line)
        }
    }

    func testRoundTripParseRender() {
        let originals = [
            "- [ ] Buy milk",
            "- [x] Old task ✅ 2026-05-20",
            "- [ ] Submit report ⏫ 📅 2026-06-01",
            "- [ ] Water plants 🔁 every week 📅 2026-05-30",
            "- [ ] Review PR #work ⏫ 📅 2026-05-25"
        ]
        for original in originals {
            guard let parsed = TaskParser.parse(line: original) else {
                XCTFail("Failed to parse: \(original)"); continue
            }
            let rendered = TaskRenderer.render(parsed)
            guard let reparsed = TaskParser.parse(line: rendered) else {
                XCTFail("Failed to reparse rendered output: \(rendered)"); continue
            }
            XCTAssertEqual(parsed, reparsed, "Round trip differs.\n  Original:  \(original)\n  Rendered:  \(rendered)")
        }
    }

    // MARK: - helpers

    private func isoDate(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)!
    }

    func testMarkdownLineDropsIndentationAndFallsBackToTheParsedTask() {
        let line = "\t  - [ ] Socks 📅 2026-12-08 #trip"
        let task = TaskParser.parse(line: line)!
        XCTAssertEqual(
            IndexedTask(task: task, path: "Trip.md", heading: nil, lineNumber: 3, line: line).markdownLine,
            "- [ ] Socks 📅 2026-12-08 #trip"
        )
        XCTAssertEqual(
            IndexedTask(task: task, path: "Trip.md", heading: nil, lineNumber: 3).markdownLine,
            "- [ ] Socks #trip 📅 2026-12-08"
        )
    }
}
