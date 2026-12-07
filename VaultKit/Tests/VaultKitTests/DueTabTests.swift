import XCTest
@testable import VaultKit

/// The automatic due tab: its rows (`TaskListBuilder.buildDueTab`) list exactly the tasks the
/// menu-bar count counts.
final class DueTabTests: XCTestCase {
    private var lisbon: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        return calendar
    }

    /// `time` on `date` in Lisbon.
    private func moment(_ date: String, _ time: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = lisbon.timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(date) \(time)")!
    }

    private func vault(_ notes: [String: [String]]) -> VaultIndex {
        VaultIndex(tasks: notes.sorted { $0.key < $1.key }.flatMap { path, lines in
            lines.enumerated().map { i, line in
                IndexedTask(task: TaskParser.parse(line: line)!, path: path, heading: nil, lineNumber: i, line: line)
            }
        })
    }

    private func descriptions(_ items: [TaskListItem]) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for case .group(let name, let tasks) in items {
            result[name] = tasks.map(\.task.description)
        }
        return result
    }

    func testListsExactlyTheCountedTasksGroupedOldestFirst() {
        let index = vault([
            "Work.md": [
                "- [ ] Report 📅 2026-12-05",
                "- [ ] Call Sam 📅 2026-12-07",
                "- [x] Done 📅 2026-12-01",
                "- [ ] Tomorrow 📅 2026-12-08",
            ],
            "Home.md": [
                "- [/] Taxes 📅 2026-11-30",
                "- [-] Cancelled 📅 2026-12-01",
                "- [ ] Groceries 📅 2026-12-07",
                "- [ ] Someday",
                "- [ ] Only scheduled ⏳ 2026-12-01",
            ],
        ])
        let now = moment("2026-12-07", "09:00")
        let result = TaskListBuilder.buildDueTab(vault: index, now: now, calendar: lisbon)

        XCTAssertEqual(result.count, index.overdueOrDueTodayCount(now: now, calendar: lisbon))
        XCTAssertEqual(result.count, 4)
        XCTAssertEqual(result.items.count, 2)
        guard case .group("Overdue", _)? = result.items.first else { return XCTFail("\(result.items)") }
        XCTAssertEqual(descriptions(result.items), [
            "Overdue": ["Taxes", "Report"],
            "Due today": ["Groceries", "Call Sam"],
        ])
    }

    func testMovesWithTheDay() {
        let index = vault(["Inbox.md": ["- [ ] Pay rent 📅 2026-12-08"]])
        XCTAssertEqual(TaskListBuilder.buildDueTab(vault: index, now: moment("2026-12-07", "23:59"), calendar: lisbon).count, 0)
        let tomorrow = TaskListBuilder.buildDueTab(vault: index, now: moment("2026-12-08", "00:01"), calendar: lisbon)
        XCTAssertEqual(descriptions(tomorrow.items), ["Due today": ["Pay rent"]])
    }

    func testIsEmptyWhenNothingIsDue() {
        let result = TaskListBuilder.buildDueTab(vault: vault(["A.md": ["- [ ] Later 📅 2027-01-01"]]), now: moment("2026-12-07", "12:00"), calendar: lisbon)
        XCTAssertEqual(result.items, [])
        XCTAssertEqual(result.count, 0)
    }
}
