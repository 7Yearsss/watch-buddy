import Foundation
import Testing
@testable import PulselingKit

/// The server's day keys stay Gregorian and zero-padded whatever the phone's calendar or time zone.
struct DayKeyTests {
    let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    let la = TimeZone(identifier: "America/Los_Angeles")!

    @Test func writesThePhonesDay() {
        // 2026-12-18 16:00 UTC is midnight in Shanghai, still the 18th's morning in Los Angeles.
        let instant = Date(timeIntervalSince1970: 1_797_609_600)
        #expect(DayKey.string(instant, timeZone: shanghai) == "2026-12-19")
        #expect(DayKey.string(instant, timeZone: la) == "2026-12-18")
        #expect(DayKey.string(DayKey.date("0987-03-04", timeZone: la)!, timeZone: la) == "0987-03-04")
    }

    @Test func readsMidnight() throws {
        let d = try #require(DayKey.date("2026-03-08", timeZone: la)) // a DST change day
        var g = Calendar(identifier: .gregorian)
        g.timeZone = la
        #expect(g.startOfDay(for: d) == d)
        #expect(g.dateComponents([.year, .month, .day], from: d) == DateComponents(year: 2026, month: 3, day: 8))
        #expect(DayKey.string(d, timeZone: la) == "2026-03-08")
    }

    @Test func monthKeyIsItsFirstDay() {
        #expect(DayKey.date("2026-12", timeZone: shanghai) == DayKey.date("2026-12-01", timeZone: shanghai))
    }

    @Test(arguments: ["", "2026", "2026-13-01", "2026-12-xx", "2026-12-18-1", "12/18/2026"])
    func refusesWhatIsntAKey(_ key: String) {
        #expect(DayKey.date(key) == nil)
    }

    /// The bug this replaced: a formatter on the phone's calendar wrote the Buddhist year.
    @Test func ignoresTheBuddhistCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = shanghai
        let d = DayKey.date("2026-12-18", timeZone: shanghai)!
        #expect(buddhist.component(.year, from: d) == 2569)
        #expect(DayKey.string(d, timeZone: shanghai) == "2026-12-18")
    }
}
