import Foundation

/// Task dates as people say them: "Today", "Tomorrow", "Friday", "3 days overdue".
///
/// Task dates are stored as midnight UTC of their calendar day (see `TaskParser`), while "today" is
/// the user's local day. Both are compared as plain calendar days, so a task due 2026-12-07 is
/// "Today" all through December 7 wherever the Mac is.
public enum RelativeDate {
    /// Which of a task's dates is described: only a past *due* date is "overdue".
    public enum Kind: Sendable {
        case due, scheduled, start
    }

    public struct Description: Equatable, Sendable {
        public let text: String
        /// Days from today: 0 today, 1 tomorrow, -1 yesterday.
        public let days: Int
        public let kind: Kind

        /// A due date before today.
        public var isOverdue: Bool { kind == .due && days < 0 }
        public var isToday: Bool { days == 0 }
    }

    public static func describe(
        _ date: Date,
        as kind: Kind = .due,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Description {
        let days = daysFromToday(to: date, now: now, calendar: calendar)
        let text: String
        switch days {
        case 0: text = "Today"
        case 1: text = "Tomorrow"
        case -1: text = "Yesterday"
        case 2...6: text = format(date, "EEEE")
        case ...(-2): text = kind == .due ? "\(-days) days overdue" : "\(-days) days ago"
        default:
            let sameYear = dayComponents(of: date).year == calendar.component(.year, from: now)
            text = format(date, sameYear ? "MMM d" : "MMM d, yyyy")
        }
        return Description(text: text, days: days, kind: kind)
    }

    /// Calendar days from the local day of `now` to the task date `date`.
    public static func daysFromToday(to date: Date, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        guard let start = utc.date(from: today), let end = utc.date(from: dayComponents(of: date)) else { return 0 }
        return utc.dateComponents([.day], from: start, to: end).day ?? 0
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func dayComponents(of date: Date) -> DateComponents {
        utc.dateComponents([.year, .month, .day], from: date)
    }

    /// English, like the rest of the app ("Today", "3 days overdue").
    private static func format(_ date: Date, _ pattern: String) -> String {
        formatters[pattern]!.string(from: date)
    }

    private static let formatters: [String: DateFormatter] = Dictionary(
        uniqueKeysWithValues: ["EEEE", "MMM d", "MMM d, yyyy"].map { pattern in
            let formatter = DateFormatter()
            formatter.calendar = utc
            formatter.timeZone = utc.timeZone
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = pattern
            return (pattern, formatter)
        }
    )
}

public extension VaultIndex {
    /// Open tasks (not done, not cancelled) anywhere in the vault that are due today or earlier:
    /// the number shown next to the menu-bar icon.
    func overdueOrDueTodayCount(now: Date = Date(), calendar: Calendar = .current) -> Int {
        overdueOrDueTodayTasks(now: now, calendar: calendar).count
    }

    /// The tasks behind `overdueOrDueTodayCount`, in vault order.
    func overdueOrDueTodayTasks(now: Date = Date(), calendar: Calendar = .current) -> [IndexedTask] {
        tasks.filter { indexed in
            guard indexed.task.isActionable, let due = indexed.task.dueDate else { return false }
            return RelativeDate.daysFromToday(to: due, now: now, calendar: calendar) <= 0
        }
    }
}
