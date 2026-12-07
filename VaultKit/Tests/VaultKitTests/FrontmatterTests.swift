import XCTest
@testable import VaultKit

final class FrontmatterTests: XCTestCase {
    func testScalarsListsAndQuotes() {
        let note = """
        ---
        title: "Website: redesign"
        status: active   # a comment
        priority: 3
        done: false
        empty:
        tags: [client, web]
        aliases:
          - Site
          - 'Home page'
        ---
        # Body
        tags: not frontmatter
        """
        let fm = Frontmatter.parse(note)
        XCTAssertEqual(fm["title"], .string("Website: redesign"))
        XCTAssertEqual(fm["status"], .string("active"))
        XCTAssertEqual(fm["priority"], .number(3))
        XCTAssertEqual(fm["done"], .bool(false))
        XCTAssertEqual(fm["empty"], .null)
        XCTAssertEqual(fm["tags"], .list([.string("client"), .string("web")]))
        XCTAssertEqual(fm["aliases"], .list([.string("Site"), .string("Home page")]))
        XCTAssertEqual(fm.count, 7)
    }

    func testNoOrUnterminatedFrontmatter() {
        XCTAssertTrue(Frontmatter.parse("# Just a note\n- [ ] task").isEmpty)
        XCTAssertTrue(Frontmatter.parse("---\ntitle: never closed\n").isEmpty)
    }

    func testNestedMapsAndMultilineStringsAreSkipped() {
        let fm = Frontmatter.parse("---\nmeta:\n  author: me\nnotes: |\n  line one\nkept: yes\n---\n")
        XCTAssertEqual(fm["kept"], .string("yes"))
        XCTAssertNil(fm["notes"])
        XCTAssertEqual(fm["meta"], .null, "nested map is not read")
    }

    func testScannerIndexesFrontmatterAndRawLines() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("P"), withIntermediateDirectories: true)
        try "---\nproject: web\n---\n- [ ] Ship ⏫\n".write(to: root.appendingPathComponent("P/Web.md"), atomically: true, encoding: .utf8)
        try "- [ ] Plain\n".write(to: root.appendingPathComponent("Inbox.md"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let index = VaultScanner.index(root: root)
        XCTAssertEqual(index.files, ["Inbox.md", "P/Web.md"])
        XCTAssertEqual(index.frontmatter, ["P/Web.md": ["project": .string("web")]])
        XCTAssertEqual(index.tasks.first { $0.path == "P/Web.md" }?.line, "- [ ] Ship ⏫")
    }

    func testInlineTagsSkipCodeHeadingsAndNumbers() {
        let doc = MarkdownDocument(content: """
        ---
        tags: [ignored-here]
        ---
        # Title #heading-tag
        Notes about #work and #home/chores, not#this, `#code`, #123.
        ```
        #fenced
        ```
        - [ ] Task #todo
        """)
        XCTAssertEqual(doc.inlineTags(), ["#heading-tag", "#work", "#home/chores", "#todo"])
    }

    func testInlineTagsReachTheEngine() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "Area: #client\n- [ ] Call back\n".write(to: root.appendingPathComponent("Client.md"), atomically: true, encoding: .utf8)
        try "- [ ] Other\n".write(to: root.appendingPathComponent("Other.md"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let index = VaultScanner.index(root: root)
        XCTAssertEqual(index.inlineTags, ["Client.md": ["#client"]])
        let engine = try TasksPluginEngine()
        engine.enableJavaScript = true
        let result = try engine.run(
            query: "filter by function task.file.tags.includes('#client')",
            queryFilePath: "Other.md", vault: index)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.groups.flatMap(\.tasks).map(\.path), ["Client.md"])
    }
}
