import XCTest
@testable import VaultKit

final class MarkdownDocumentTests: XCTestCase {
    func testFindsHeadings() {
        let doc = MarkdownDocument(content: """
        # Title
        Body text.
        ## Today
        - [ ] First
        ## Tomorrow
        - [ ] Second
        """)
        let headings = doc.headings()
        XCTAssertEqual(headings.map(\.text), ["Title", "Today", "Tomorrow"])
        XCTAssertEqual(headings.map(\.level), [1, 2, 2])
    }

    func testBodyRangeBoundsAtNextSameLevelHeading() {
        let doc = MarkdownDocument(content: """
        ## Today
        - [ ] First
        - [ ] Second
        ## Tomorrow
        - [ ] Third
        """)
        let range = doc.bodyRange(underHeading: "Today")
        XCTAssertEqual(range, 1..<3)
    }

    func testBodyRangeExtendsThroughDeeperSubheadings() {
        let doc = MarkdownDocument(content: """
        ## Today
        - [ ] First
        ### Subsection
        - [ ] Sub
        ## Tomorrow
        - [ ] Third
        """)
        let range = doc.bodyRange(underHeading: "Today")
        XCTAssertEqual(range, 1..<4) // includes subheading + sub-item, stops at "## Tomorrow"
    }

    func testPrependTaskUnderHeadingInsertsAtTopOfSection() {
        var doc = MarkdownDocument(content: """
        ## Today
        - [ ] First
        ## Tomorrow
        """)
        let line = doc.prependTaskLine("- [ ] Newest", underHeading: "Today")
        XCTAssertEqual(line, 1) // right after the heading, above the existing task
        XCTAssertEqual(doc.renderedContent(), """
        ## Today
        - [ ] Newest
        - [ ] First
        ## Tomorrow
        """)
    }

    func testPrependTaskNoHeadingInsertsAtTopOfFile() {
        var doc = MarkdownDocument(content: "# Inbox\n- [ ] Existing\n")
        let line = doc.prependTaskLine("- [ ] Newest", underHeading: nil)
        XCTAssertEqual(line, 0)
        XCTAssertEqual(doc.renderedContent(), "- [ ] Newest\n# Inbox\n- [ ] Existing\n")
    }

    func testPrependTaskNoHeadingInsertsBelowFrontmatter() {
        var doc = MarkdownDocument(content: "---\ntitle: Inbox\n---\n# Inbox\n- [ ] Existing\n")
        doc.prependTaskLine("- [ ] Newest", underHeading: nil)
        // Frontmatter must stay first; the task lands right after it.
        XCTAssertEqual(doc.renderedContent(), "---\ntitle: Inbox\n---\n- [ ] Newest\n# Inbox\n- [ ] Existing\n")
    }

    func testPrependCreatesMissingHeading() {
        var doc = MarkdownDocument(content: "# Notes\n\nSome text.\n")
        doc.prependTaskLine("- [ ] New thing", underHeading: "Inbox")
        let out = doc.renderedContent()
        XCTAssertTrue(out.contains("## Inbox"))
        XCTAssertTrue(out.contains("- [ ] New thing"))
    }

    func testTasksUnderHeading() {
        let doc = MarkdownDocument(content: """
        ## Today
        Some preamble.
        - [ ] First ⏫
        - [x] Second ✅ 2026-05-01
        ## Tomorrow
        - [ ] Third
        """)
        let tasks = doc.tasks(underHeading: "Today")
        XCTAssertEqual(tasks.count, 2)
        XCTAssertEqual(tasks[0].task.description, "First")
        XCTAssertEqual(tasks[0].task.priority, .high)
        XCTAssertEqual(tasks[0].lineNumber, 2)
        XCTAssertTrue(tasks[1].task.isDone)
    }

    // MARK: - Code-fence awareness (the "simple task lost among queries" bug)

    func testHashLineInsideFenceDoesNotTruncateBody() {
        // Reproduction: a `#` line inside a ```tasks block was parsed as a real heading,
        // ending the "Today" body early and hiding the plain task below the block.
        let doc = MarkdownDocument(content: """
        ## Today
        Some preamble.
        ```tasks
        not done
        # tasks query comment that looks like a heading
        due before tomorrow
        ```
        - [ ] Real task that must be found
        ## Tomorrow
        - [ ] Other
        """)
        let tasks = doc.tasks(underHeading: "Today")
        XCTAssertEqual(tasks.map(\.task.description), ["Real task that must be found"])
    }

    func testTasksInsideFenceAreNotParsed() {
        let doc = MarkdownDocument(content: """
        # Examples
        Here is how a task looks:
        ```markdown
        - [ ] this is just an example, not a real task
        ```
        - [ ] this is a real task
        """)
        let tasks = doc.tasks(underHeading: nil)
        XCTAssertEqual(tasks.map(\.task.description), ["this is a real task"])
    }

    func testHeadingsIgnoreFencedContent() {
        let doc = MarkdownDocument(content: """
        # Real Heading
        ```dataview
        # not a heading
        TABLE foo
        ```
        ## Another Real Heading
        """)
        XCTAssertEqual(doc.headings().map(\.text), ["Real Heading", "Another Real Heading"])
    }

    func testWholeFileScanFindsTaskAmidQueriesAndProse() {
        let doc = MarkdownDocument(content: """
        Random intro text.
        ```base
        filters:
          - file.hasTag("todo")
        ```
        Some more prose with a #tag in it.
        - [ ] The one simple task
        """)
        let tasks = doc.tasks(underHeading: nil)
        XCTAssertEqual(tasks.map(\.task.description), ["The one simple task"])
    }

    func testPrependPreservesBlankLinesInSection() {
        var doc = MarkdownDocument(content: """
        ## Today
        - [ ] First


        ## Tomorrow
        - [ ] Third
        """)
        doc.prependTaskLine("- [ ] Newest", underHeading: "Today")
        // New task goes right under the heading; the rest of the section is untouched.
        XCTAssertTrue(doc.renderedContent().contains("## Today\n- [ ] Newest\n- [ ] First\n\n\n## Tomorrow"))
    }

    // MARK: - Query blocks in callouts (#47)

    func testQueryBlocksInsideCalloutsAndBlockquotes() {
        let doc = MarkdownDocument(content: """
        # Dashboard
        > [!todo] Today
        > ```tasks
        > not done
        > due today
        > ```

        ## Later
        > > ```tasks
        > > due after today
        > > ```
        """)
        let blocks = doc.taskQueryBlocks()
        XCTAssertEqual(blocks.map(\.query), ["not done\ndue today", "due after today"])
        XCTAssertEqual(blocks.map(\.heading), ["Dashboard", "Later"])
    }

    func testTaskLinesInsideAQuotedCodeBlockAreNotTasks() {
        let doc = MarkdownDocument(content: """
        > Example:
        > ```markdown
        > - [ ] not a real task
        > ```
        - [ ] Real task
        """)
        XCTAssertEqual(doc.indexedTasks().map(\.task.description), ["Real task"])
    }

    func testAQuotedBlockEndsWithItsQuote() {
        let doc = MarkdownDocument(content: """
        > ```tasks
        > not done
        - [ ] After the callout
        ```tasks
        done
        ```
        """)
        XCTAssertEqual(doc.taskQueryBlocks().map(\.query), ["not done", "done"])
        XCTAssertEqual(doc.indexedTasks().map(\.task.description), ["After the callout"])
    }

    // MARK: - List nesting

    /// Issue #49: subtasks inside a callout nest under their parent, measured after the `>`.
    func testNestingInsideCalloutsAndNumberedLists() {
        let doc = MarkdownDocument(content: """
        > [!todo] Trip
        > - [ ] Pack
        >     - [ ] Socks
        > 1. [ ] Book hotel
        - [ ] Outside the callout
        """)
        XCTAssertEqual(doc.listNestingLevels(), [nil, 0, 1, 0, 0])
        XCTAssertEqual(doc.indexedTasks().map(\.task.description), ["Pack", "Socks", "Book hotel", "Outside the callout"])
    }

    func testNestingLevelsFollowIndentation() {
        let doc = MarkdownDocument(content: """
        - [ ] Top
          - [ ] Two spaces
            - [ ] Four spaces
          - [ ] Back to one
        - [ ] Top again
        \t- [ ] Tab
        \t\t- [ ] Two tabs
        """)
        XCTAssertEqual(doc.listNestingLevels(), [0, 1, 2, 1, 0, 1, 2])
    }

    func testASubtaskUnderAPlainBulletIsNested() {
        let doc = MarkdownDocument(content: """
        - Groceries
            1. [ ] Milk
            - [ ] Bread
        """)
        XCTAssertEqual(doc.listNestingLevels(), [0, 1, 1])
        XCTAssertEqual(doc.indexedTasks().map(\.nestingLevel), [1, 1], "a numbered task is a task too (#49)")
    }

    func testBlankLinesAndContinuationTextKeepTheList() {
        let doc = MarkdownDocument(content: """
        - [ ] Parent

          More about the parent.
          - [ ] Child
        """)
        XCTAssertEqual(doc.listNestingLevels(), [0, nil, nil, 1])
    }

    func testAParagraphOrHeadingEndsTheList() {
        let doc = MarkdownDocument(content: """
        - [ ] Parent
        Some text.
          - [ ] Not a child
        ## Heading
            - [ ] Also top level
        """)
        XCTAssertEqual(doc.listNestingLevels(), [0, nil, 0, nil, 0])
    }

    func testNonListLinesHaveNoLevel() {
        let doc = MarkdownDocument(content: "-not a list\n- \n1.5 apples\n2) item\n+ item")
        XCTAssertEqual(doc.listNestingLevels(), [nil, 0, nil, 0, 0])
    }
}
