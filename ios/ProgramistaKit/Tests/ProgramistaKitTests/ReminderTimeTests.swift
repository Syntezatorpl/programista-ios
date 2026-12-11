import Foundation
import Testing

@testable import ProgramistaKit

/// Czy obraz ma bazę stref czasowych (`tzdata`). Na iOS zawsze; na Linuksie zależy od obrazu.
let systemWarsawZone = TimeZone(identifier: "Europe/Warsaw")

@Suite("Przypomnienia: czas polski (sekcja 6.3)")
struct ReminderPolishTimeTests {
    private func utc(_ text: String) -> Date {
        ReminderDateFormat.date(from: text)!
    }

    @Test func winterAndSummerOffsets() {
        #expect(reminderZone.secondsFromGMT(at: utc("2026-12-10T12:00:00Z")) == 3600)
        #expect(reminderZone.secondsFromGMT(at: utc("2026-07-01T12:00:00Z")) == 7200)
        #expect(warsaw("2026-12-10", "19:30") == utc("2026-12-10T18:30:00Z"))
        #expect(warsaw("2026-07-01", "19:30") == utc("2026-07-01T17:30:00Z"))
    }

    /// Ostatnia niedziela marca i października, 01:00 UTC.
    @Test func transitionDays() {
        // 2026: 29 marca i 25 października.
        #expect(reminderZone.secondsFromGMT(at: utc("2026-03-29T00:59:59Z")) == 3600)
        #expect(reminderZone.secondsFromGMT(at: utc("2026-03-29T01:00:00Z")) == 7200)
        #expect(reminderZone.secondsFromGMT(at: utc("2026-10-25T00:59:59Z")) == 7200)
        #expect(reminderZone.secondsFromGMT(at: utc("2026-10-25T01:00:00Z")) == 3600)
        // 2027: 28 marca i 31 października (31 października to niedziela).
        #expect(reminderZone.secondsFromGMT(at: utc("2027-03-28T01:00:00Z")) == 7200)
        #expect(reminderZone.secondsFromGMT(at: utc("2027-10-31T00:30:00Z")) == 7200)
        #expect(reminderZone.secondsFromGMT(at: utc("2027-10-31T01:00:00Z")) == 3600)
        // Program o 20:00 w dniu zmiany ma już czas letni.
        #expect(warsaw("2026-03-29", "20:00") == utc("2026-03-29T18:00:00Z"))
        #expect(warsaw("2026-10-25", "20:00") == utc("2026-10-25T19:00:00Z"))
    }

    /// Godzina nieistniejąca: 02:30 w ostatnią niedzielę marca → chwila zmiany (03:00 czasu letniego).
    @Test func nonexistentHourMovesToTransition() {
        let date = warsaw("2026-03-29", "02:30")
        #expect(date == utc("2026-03-29T01:00:00Z"))
        #expect(reminderZone.local(date).time == time("03:00"))
    }

    /// Godzina powtórzona: 02:30 w ostatnią niedzielę października → pierwsze wystąpienie (czas letni).
    @Test func repeatedHourUsesFirstOccurrence() {
        #expect(warsaw("2026-10-25", "02:30") == utc("2026-10-25T00:30:00Z"))
    }

    @Test func localDayAndTime() {
        let local = reminderZone.local(utc("2026-12-10T23:30:00Z"))
        #expect(local.day == day("2026-12-11"))
        #expect(local.time == time("00:30"))
        #expect(reminderZone.day(of: utc("2026-07-01T22:30:00Z")) == day("2026-07-02"))
    }

    /// Reguła wbudowana zgadza się z bazą stref systemu (tam, gdzie baza jest) co godzinę przez
    /// lata 2024–2032, a obie drogi dają te same chwile dla godzin zmiany czasu.
    @Test(.enabled(if: systemWarsawZone != nil, "obraz bez bazy stref czasowych"))
    func builtInMatchesSystemZone() throws {
        let system = try #require(systemWarsawZone)
        let start = utc("2024-01-01T00:00:00Z")
        var mismatches = 0
        for hour in 0..<(9 * 366 * 24) {
            let date = start.addingTimeInterval(TimeInterval(hour * 3600))
            if system.secondsFromGMT(for: date) != PolishTimeZone.builtIn.secondsFromGMT(at: date) {
                mismatches += 1
            }
        }
        #expect(mismatches == 0)
        let systemZone = PolishTimeZone(systemZone: system)
        #expect(systemZone.usesSystemZone)
        for (iso, clock) in [("2026-03-29", "02:30"), ("2026-10-25", "02:30"), ("2026-12-10", "19:30"), ("2026-07-01", "00:10")] {
            #expect(systemZone.date(day: day(iso), time: time(clock)) == warsaw(iso, clock))
        }
    }

    /// Informacja do dziennika: czy obraz `swift:6.3.3-noble` ma bazę stref.
    @Test func reportsZoneSource() {
        print("Strefa Europe/Warsaw z bazy systemu: \(systemWarsawZone != nil ? "tak" : "nie (reguła wbudowana)")")
        #expect(PolishTimeZone.standard.usesSystemZone == (systemWarsawZone != nil))
        #expect(!PolishTimeZone.builtIn.usesSystemZone)
    }

    @Test func dateFormatRoundTrip() {
        let date = warsaw("2026-12-10", "19:30")
        #expect(ReminderDateFormat.string(date, zone: reminderZone) == "2026-12-10T19:30:00+01:00")
        #expect(ReminderDateFormat.string(warsaw("2026-07-01", "07:05"), zone: reminderZone) == "2026-07-01T07:05:00+02:00")
        #expect(ReminderDateFormat.date(from: "2026-12-10T19:30:00+01:00") == date)
        #expect(ReminderDateFormat.date(from: "2026-12-10T18:30:00Z") == date)
        #expect(ReminderDateFormat.date(from: "2026-12-10 19:30") == nil)
        #expect(ReminderDateFormat.date(from: "2026-12-10T19:30:00+0100") == nil)
    }
}

@Suite("Przypomnienia: dzień emisji po północy (sekcja 6.4)")
struct ReminderBroadcastDayTests {
    /// Godziny ze sprawdzenia 2026-12-09 (TVP 1, Teleman, narzędzie wiersza poleceń mostu):
    /// strona od 01:35, drobny skok wstecz 04:50 → 04:40, po 23:05 jeszcze 00:10, 02:10, 03:55, 04:40.
    static let telemanNight = [
        "01:35", "03:00", "04:50", "04:40", "05:25", "06:00", "08:00", "12:00", "16:00", "19:30", "20:05", "23:05",
        "00:10", "02:10", "03:55", "04:40",
    ]

    @Test func telemanListCrossesMidnight() {
        let days = BroadcastDayResolver.calendarDays(
            days: Array(repeating: day("2026-12-09"), count: Self.telemanNight.count),
            starts: Self.telemanNight.map(time)
        )
        #expect(days.prefix(12).allSatisfy { $0 == day("2026-12-09") })
        #expect(days.suffix(4).allSatisfy { $0 == day("2026-12-10") })
    }

    @Test func minorDisorderDoesNotMoveDay() {
        let days = BroadcastDayResolver.calendarDays(days: [day("2026-12-09"), day("2026-12-09")], starts: [time("04:50"), time("04:40")])
        #expect(days == [day("2026-12-09"), day("2026-12-09")])
        // Spadek o dokładnie 6 godzin — jeszcze nie („więcej niż 6 godzin”).
        let edge = BroadcastDayResolver.calendarDays(days: [day("2026-12-09"), day("2026-12-09")], starts: [time("12:00"), time("06:00")])
        #expect(edge == [day("2026-12-09"), day("2026-12-09")])
    }

    /// Radio: strony 00:00–23:59 bez spadku godziny — dzień zostaje.
    @Test func radioListStaysOnDay() {
        let starts = ["00:00", "02:00", "05:00", "06:00", "09:00", "12:00", "18:00", "21:00", "23:00"].map(time)
        let days = BroadcastDayResolver.calendarDays(days: Array(repeating: day("2026-12-09"), count: starts.count), starts: starts)
        #expect(days.allSatisfy { $0 == day("2026-12-09") })
    }

    /// Dostawca sam podał dzień następny — bez drugiego przesunięcia; pozycja bez godziny
    /// dzieli dzień poprzedniej.
    @Test func providerDayAndMissingStart() {
        let days = BroadcastDayResolver.calendarDays(
            days: [day("2026-12-09"), day("2026-12-09"), day("2026-12-10"), day("2026-12-10")],
            starts: [time("23:00"), nil, time("00:30"), time("01:00")]
        )
        #expect(days == [day("2026-12-09"), day("2026-12-09"), day("2026-12-10"), day("2026-12-10")])
        let afterMidnight = BroadcastDayResolver.calendarDays(
            days: Array(repeating: day("2026-12-09"), count: 3), starts: [time("23:00"), time("00:30"), nil]
        )
        #expect(afterMidnight == [day("2026-12-09"), day("2026-12-10"), day("2026-12-10")])
    }

    /// Kandydaci z listy: program po północy dostaje właściwą noc.
    @Test func candidatesUseBroadcastDay() {
        let items = [reminderItem("23:05", "Film", day: "2026-12-09"), reminderItem("00:10", "Film nocny", day: "2026-12-09")]
        let candidates = ReminderCandidates.forList(items, source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-09")), zone: reminderZone)
        #expect(candidates[1].day == day("2026-12-09"))
        #expect(candidates[1].broadcastDay == day("2026-12-10"))
        #expect(candidates[1].startDate == warsaw("2026-12-10", "00:10"))
        #expect(candidates[0].startDate == warsaw("2026-12-09", "23:05"))
    }

    /// Ten sam program na końcu strony jednego dnia i na początku następnego — ten sam klucz.
    @Test func sameProgramFromTwoPagesHasSameKey() {
        let evening = ReminderCandidates.forList(
            [reminderItem("23:05", "Film", day: "2026-12-09"), reminderItem("01:35", "Noc", day: "2026-12-09")],
            source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-09")), zone: reminderZone
        )[1]
        let morning = ReminderCandidates.forList(
            [reminderItem("01:35", "Noc", day: "2026-12-10"), reminderItem("05:25", "Poranek", day: "2026-12-10")],
            source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-10")), zone: reminderZone
        )[0]
        #expect(evening.programKey == morning.programKey)
    }
}

@Suite("Przypomnienia: Teraz w TV (sekcja 6.4)")
struct ReminderNowTvTimeTests {
    private func nowTvItem(_ start: String, end: String? = nil, current: Bool = false) -> NowTvItem {
        NowTvItem(
            source: Station(providerId: "teleman", sourceId: "TVP-2", name: "TVP 2"),
            start: time(start), end: end.map(time), title: "Film na dobranoc",
            isCurrent: current, status: current ? "Teraz" : "Za chwilę", summary: "Status: Rozpocznie się za chwilę"
        )
    }

    @Test func upcomingTodayBeforeMidnight() {
        let candidate = ReminderCandidates.forNowTv(nowTvItem("20:05"), now: warsaw("2026-12-10", "19:00"), zone: reminderZone)
        #expect(candidate.startDate == warsaw("2026-12-10", "20:05"))
        #expect(candidate.day == day("2026-12-10"))
        #expect(candidate.stationKey == ReminderStationKey(kind: .tv, providerId: "teleman", sourceId: "TVP-2"))
        #expect(candidate.source == .nowTv)
    }

    @Test func upcomingAfterMidnight() {
        let candidate = ReminderCandidates.forNowTv(nowTvItem("00:30"), now: warsaw("2026-12-10", "23:10"), zone: reminderZone)
        #expect(candidate.startDate == warsaw("2026-12-11", "00:30"))
        #expect(candidate.day == day("2026-12-11"))
    }

    /// Program, który zaczął się przed chwilą (do 5 minut), nadal jest dziś — nie jutro.
    @Test func lookBackFiveMinutes() {
        let start = NowTvBroadcast.start(of: time("19:58"), now: warsaw("2026-12-10", "20:01"), zone: reminderZone)
        #expect(start.date == warsaw("2026-12-10", "19:58"))
        let candidate = ReminderCandidates.forNowTv(nowTvItem("19:58"), now: warsaw("2026-12-10", "20:01"), zone: reminderZone)
        #expect(ReminderUnavailability.evaluate(candidate, now: warsaw("2026-12-10", "20:01")) == .onAir)
    }

    /// Sekcja „Teraz” — brak opcji (program jest emitowany), także dawno rozpoczęty.
    @Test func currentProgramIsOnAir() {
        let now = warsaw("2026-12-10", "20:30")
        let candidate = ReminderCandidates.forNowTv(nowTvItem("18:00", current: true), now: now, zone: reminderZone)
        #expect(candidate.startDate == warsaw("2026-12-10", "18:00"))
        #expect(ReminderUnavailability.evaluate(candidate, now: now) == .onAir)
        let afterMidnight = ReminderCandidates.forNowTv(nowTvItem("23:30", end: "01:15", current: true), now: warsaw("2026-12-11", "00:20"), zone: reminderZone)
        #expect(afterMidnight.startDate == warsaw("2026-12-10", "23:30"))
        #expect(ReminderUnavailability.evaluate(afterMidnight, now: warsaw("2026-12-11", "00:20")) == .onAir)
    }
}
