import XCTest
@testable import VaultKit

final class RelativeDateTests: XCTestCase {
    /// A task date as `TaskParser` stores it: midnight UTC.
    private func day(_ text: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: text)!
    }

    /// `time` on `date` in `zone`, e.g. a Mac in Lisbon at 23:30.
    private func moment(_ date: String, _ time: String, in zone: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: zone)
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(date) \(time)")!
    }

    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    /// Describes `date` on Monday 2026-12-07 at noon in Lisbon.
    private func text(_ date: String, as kind: RelativeDate.Kind = .due, today: String = "2026-12-07") -> String {
        RelativeDate.describe(day(date), as: kind, now: moment(today, "12:00", in: "Europe/Lisbon"), calendar: calendar("Europe/Lisbon")).text
    }

    func testNearbyDays() {
        XCTAssertEqual(text("2026-12-07"), "Today")
        XCTAssertEqual(text("2026-12-08"), "Tomorrow")
        XCTAssertEqual(text("2026-12-06"), "Yesterday")
    }

    func testWeekdaysWithinTheNextSixDays() {
        XCTAssertEqual(text("2026-12-09"), "Wednesday")
        XCTAssertEqual(text("2026-12-13"), "Sunday")
        XCTAssertEqual(text("2026-12-14"), "Dec 14", "a week out is a date, not next Monday")
    }

    func testPastDueDatesAreOverdueOtherPastDatesAreAgo() {
        XCTAssertEqual(text("2026-12-04"), "3 days overdue")
        XCTAssertEqual(text("2026-12-04", as: .scheduled), "3 days ago")
        XCTAssertEqual(text("2026-12-04", as: .start), "3 days ago")
        XCTAssertEqual(text("2026-12-06", as: .scheduled), "Yesterday")
    }

    func testLaterDatesShowTheYearOnlyWhenItDiffers() {
        XCTAssertEqual(text("2026-12-31"), "Dec 31")
        XCTAssertEqual(text("2027-01-15"), "Jan 15, 2027")
    }

    func testAcrossMonthAndYearEnds() {
        XCTAssertEqual(text("2026-12-01", today: "2026-11-30"), "Tomorrow")
        XCTAssertEqual(text("2026-11-30", today: "2026-12-01"), "Yesterday")
        XCTAssertEqual(text("2027-01-01", today: "2026-12-31"), "Tomorrow")
        XCTAssertEqual(text("2026-12-31", today: "2027-01-01"), "Yesterday")
        XCTAssertEqual(text("2027-01-02", today: "2026-12-29"), "Saturday")
        XCTAssertEqual(text("2026-12-25", today: "2027-01-01"), "7 days overdue")
        XCTAssertEqual(text("2028-03-01", today: "2028-02-28"), "Wednesday", "2028 is a leap year: Feb 29 is in between")
    }

    func testTodayIsTheLocalDayNotTheUTCDay() {
        // 23:30 on Dec 7 in Los Angeles is already Dec 8 in UTC.
        let lateEvening = moment("2026-12-07", "23:30", in: "America/Los_Angeles")
        let la = calendar("America/Los_Angeles")
        XCTAssertEqual(RelativeDate.describe(day("2026-12-07"), now: lateEvening, calendar: la).text, "Today")
        // 00:30 on Dec 8 in Tokyo is still Dec 7 in UTC.
        let earlyMorning = moment("2026-12-08", "00:30", in: "Asia/Tokyo")
        let tokyo = calendar("Asia/Tokyo")
        XCTAssertEqual(RelativeDate.describe(day("2026-12-08"), now: earlyMorning, calendar: tokyo).text, "Today")
        XCTAssertEqual(RelativeDate.describe(day("2026-12-07"), now: earlyMorning, calendar: tokyo).text, "Yesterday")
    }

    func testFlags() {
        let now = moment("2026-12-07", "12:00", in: "Europe/Lisbon")
        let lisbon = calendar("Europe/Lisbon")
        XCTAssertTrue(RelativeDate.describe(day("2026-12-06"), now: now, calendar: lisbon).isOverdue)
        XCTAssertFalse(RelativeDate.describe(day("2026-12-06"), as: .scheduled, now: now, calendar: lisbon).isOverdue)
        XCTAssertTrue(RelativeDate.describe(day("2026-12-07"), now: now, calendar: lisbon).isToday)
        XCTAssertFalse(RelativeDate.describe(day("2026-12-07"), now: now, calendar: lisbon).isOverdue)
    }

    func testOverdueOrDueTodayCount() {
        let lines = [
            "- [ ] Overdue 📅 2026-12-01",
            "- [ ] Due today 📅 2026-12-07",
            "- [/] In progress, due today 📅 2026-12-07",
            "- [ ] Tomorrow 📅 2026-12-08",
            "- [ ] No date",
            "- [x] Done but overdue 📅 2026-12-01",
            "- [-] Cancelled but overdue 📅 2026-12-01",
            "- [ ] Only scheduled ⏳ 2026-12-01",
        ]
        let vault = VaultIndex(tasks: lines.enumerated().map { i, line in
            IndexedTask(task: TaskParser.parse(line: line)!, path: "Inbox.md", heading: nil, lineNumber: i, line: line)
        })
        let now = moment("2026-12-07", "12:00", in: "Europe/Lisbon")
        XCTAssertEqual(vault.overdueOrDueTodayCount(now: now, calendar: calendar("Europe/Lisbon")), 3)
        let nextDay = moment("2026-12-08", "00:01", in: "Europe/Lisbon")
        XCTAssertEqual(vault.overdueOrDueTodayCount(now: nextDay, calendar: calendar("Europe/Lisbon")), 4, "the count moves with the day")
    }
}
