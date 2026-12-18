import Foundation

/// The server's day keys ("yyyy-MM-dd", and "yyyy-MM" for a month), always in the Gregorian calendar.
///
/// One place for them because a formatter or calendar left on the phone's own settings writes the wrong key: with the
/// Buddhist calendar (Thailand's default) "yyyy" is 2569, with the Japanese one it's the era year, and HealthKit was
/// asked about a day ~543 years ago. It also saves building a `DateFormatter` on every call, which several screens did
/// while drawing.
public enum DayKey {
    private static let gregorian = Calendar(identifier: .gregorian)

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var c = gregorian
        c.timeZone = timeZone
        return c
    }

    /// "2026-12-18" for the day `date` falls on in `timeZone` (the phone's by default).
    public static func string(_ date: Date, timeZone: TimeZone = .current) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return pad(c.year ?? 0, 4) + "-" + pad(c.month ?? 0, 2) + "-" + pad(c.day ?? 0, 2)
    }

    /// Midnight starting that day in `timeZone`; nil when `key` isn't "yyyy-MM-dd". "yyyy-MM" gives the month's first day.
    public static func date(_ key: String, timeZone: TimeZone = .current) -> Date? {
        let parts = key.split(separator: "-").map { Int($0) }
        guard parts.count == 2 || parts.count == 3, !parts.contains(nil) else { return nil }
        let year = parts[0]!, month = parts[1]!, day = parts.count == 3 ? parts[2]! : 1
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        return calendar(timeZone).date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func pad(_ n: Int, _ width: Int) -> String {
        let s = String(n)
        return s.count >= width ? s : String(repeating: "0", count: width - s.count) + s
    }
}
