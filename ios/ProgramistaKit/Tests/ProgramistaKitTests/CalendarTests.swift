import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Dzień kalendarzowy i godzina")
struct CalendarTests {
    @Test func parsesAndFormatsIsoDates() {
        #expect(CalendarDay(iso: "2026-12-08")?.iso == "2026-12-08")
        #expect(CalendarDay(iso: "1995-03-01") == CalendarDay(year: 1995, month: 3, day: 1))
        #expect(CalendarDay(iso: "2024-02-29") != nil)
        #expect(CalendarDay(iso: "2026-02-29") == nil)
        #expect(CalendarDay(iso: "2026-13-01") == nil)
        #expect(CalendarDay(iso: "2026-1-01") == nil)
        #expect(CalendarDay(iso: "2026-12-08T10:00") == nil)
        #expect(CalendarDay(iso: "") == nil)
        #expect(CalendarDay(year: 2026, month: 4, day: 31) == nil)
        #expect(CalendarDay(year: 900, month: 1, day: 5)?.iso == "0900-01-05")
    }

    @Test func weekdaysWithoutSystemCalendar() {
        #expect(day("1970-01-01").weekday == .thursday)
        #expect(day("2026-12-07").weekday == .monday)
        #expect(day("2026-12-08").weekday == .tuesday)
        #expect(day("2026-12-13").weekday == .sunday)
        #expect(day("2000-02-29").weekday == .tuesday)
        #expect(day("1995-03-01").weekday == .wednesday)
        #expect(day("1969-12-31").weekday == .wednesday)
        #expect(day("2027-01-01").weekday == .friday)
    }

    @Test func arithmeticAcrossMonthsYearsAndLeapDays() {
        #expect(day("2026-12-31").adding(days: 1) == day("2027-01-01"))
        #expect(day("2024-02-28").adding(days: 1) == day("2024-02-29"))
        #expect(day("2026-02-28").adding(days: 1) == day("2026-03-01"))
        #expect(day("2026-03-01").adding(days: -1) == day("2026-02-28"))
        #expect(day("2026-12-08").days(until: day("2026-12-21")) == 13)
        #expect(day("2026-12-08").days(until: day("1995-03-01")) < 0)
        #expect(day("1970-01-01").daysSinceEpoch == 0)
        #expect(CalendarDay(daysSinceEpoch: day("2026-12-08").daysSinceEpoch) == day("2026-12-08"))
        #expect(day("2026-12-07") < day("2026-12-08"))
        #expect(day("2025-12-31") < day("2026-01-01"))
    }

    @Test func clockTimes() {
        #expect(ClockTime(text: "19:30")?.text == "19:30")
        #expect(ClockTime(text: "9:05")?.text == "09:05")
        #expect(ClockTime(text: "00:00")?.minutesSinceMidnight == 0)
        #expect(ClockTime(text: "24:00") == nil)
        #expect(ClockTime(text: "19:60") == nil)
        #expect(ClockTime(text: "19:3") == nil)
        #expect(ClockTime(text: "19:30:00") == nil)
        #expect(time("06:00") < time("19:30"))
    }

    @Test func codableUsesContractFormats() throws {
        struct Sample: Codable, Equatable {
            let day: CalendarDay
            let start: ClockTime?
            let end: ClockTime?
        }
        let json = Data(#"{"day":"2026-12-08","start":"19:30","end":null}"#.utf8)
        let sample = try JSONDecoder().decode(Sample.self, from: json)
        #expect(sample == Sample(day: fixtureToday, start: time("19:30"), end: nil))
        #expect(try jsonValue(sample) == .object(["day": .string("2026-12-08"), "start": .string("19:30")]))
        let bad = Data(#"{"day":"08.12.2026","start":null,"end":null}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Sample.self, from: bad) }
    }

    @Test func systemClockUsesInjectedCalendar() {
        // 2026-12-07 23:30 UTC to już 2026-12-08 w strefie UTC+1.
        let instant = Date(timeIntervalSince1970: Double(day("2026-12-07").daysSinceEpoch) * 86_400 + 23.5 * 3600)
        var warsaw = Calendar(identifier: .gregorian)
        warsaw.timeZone = TimeZone(secondsFromGMT: 3600)!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(SystemDayClock(calendar: warsaw, now: { instant }).today() == day("2026-12-08"))
        #expect(SystemDayClock(calendar: utc, now: { instant }).today() == day("2026-12-07"))
        #expect(FixedDayClock(fixtureToday).today() == fixtureToday)
    }
}
