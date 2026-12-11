import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: skala ustawień (sekcje 5.2 i 5.3)")
struct ReminderScaleTests {
    @Test func leadScaleHasSeventeenPositions() {
        // Decyzja właściciela 3 (2026-12-10): 13 pozycji.
        #expect(ReminderScale.leadMinutes == [0, 5, 10, 15, 30, 45, 60, 90, 120, 180, 360, 720, 1440])
        #expect(ReminderScale.leadMinutes.count == 13)
        #expect(ReminderScale.maximumLeadIndex == 12)
        #expect(ReminderScale.leadIndex(for: 15) == 3)
        #expect(ReminderScale.leadMinutes(atIndex: 3) == 15)
        #expect(ReminderScale.leadMinutes(atIndex: -3) == 0)
        #expect(ReminderScale.leadMinutes(atIndex: 40) == 1440)
        // Od 15 minut do godziny 3 ruchy palcem, do doby 9.
        #expect(ReminderScale.leadIndex(for: 60) - ReminderScale.leadIndex(for: 15) == 3)
        #expect(ReminderScale.leadIndex(for: 1440) - ReminderScale.leadIndex(for: 15) == 9)
    }

    @Test func intervalsAndDefaults() {
        // Decyzja właściciela 4 (2026-12-10): 2, 5, 10, 15, 30 minut, godzina.
        #expect(ReminderScale.intervalMinutes == [2, 5, 10, 15, 30, 60])
        let settings = ReminderSettings()
        #expect(settings.leadMinutes == 15)
        #expect(settings.repeats == false)
        #expect(settings.intervalMinutes == 5)
        #expect(settings.defaultTiming == ReminderTiming(leadMinutes: 15))
        #expect(ReminderSettings(repeats: true).defaultTiming == ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        // Odstępy działają tylko przed emisją.
        #expect(ReminderSettings(leadMinutes: 0, repeats: true).defaultTiming == ReminderTiming(leadMinutes: 0))
        #expect(ReminderTiming(leadMinutes: 0, intervalMinutes: 5).intervalMinutes == nil)
    }

    @Test func outOfScaleValuesAreNormalized() {
        #expect(ReminderSettings(leadMinutes: 14, intervalMinutes: 7).leadMinutes == 15)
        #expect(ReminderSettings(leadMinutes: 14, intervalMinutes: 7).intervalMinutes == 5)
        #expect(ReminderScale.normalizedInterval(45) == 30)
        #expect(ReminderScale.normalizedInterval(1) == 2)
        #expect(ReminderScale.normalizedLead(5000) == 1440)
        // Pozycje usunięte ze skali 2026-12-10 (minuta, 2, 3 i 20 minut) — najbliższa pozostała.
        #expect(ReminderScale.normalizedLead(1) == 0)
        #expect(ReminderScale.normalizedLead(3) == 5)
        #expect(ReminderScale.normalizedLead(20) == 15)
    }
}

@Suite("Przypomnienia: seria powiadomień (sekcja 5.3)")
struct ReminderSeriesTests {
    private func offsets(_ lead: Int, _ interval: Int? = nil) -> [Int] {
        ReminderSeries.offsets(ReminderTiming(leadMinutes: lead, intervalMinutes: interval))
    }

    /// Przykłady z projektu.
    @Test func designExamples() {
        #expect(offsets(15) == [15])
        #expect(offsets(15, 5) == [15, 10, 5, 0])
        #expect(offsets(30, 10) == [30, 20, 10, 0])
        #expect(offsets(45, 10) == [45, 35, 25, 15, 5])
        #expect(offsets(10, 15) == [10])
        #expect(offsets(1440, 5) == [1440, 40, 35, 30, 25, 20, 15, 10, 5, 0])
    }

    @Test func boundaries() {
        // L = 0.
        #expect(offsets(0) == [0])
        #expect(offsets(0, 5) == [0])
        // I = L: drugie w chwili rozpoczęcia.
        #expect(offsets(15, 15) == [15, 0])
        // I > L: jedno.
        #expect(offsets(15, 30) == [15])
        // Limit 10: pierwsze i 9 ostatnich.
        let long = offsets(120, 2)
        #expect(long.count == 10)
        #expect(long == [120, 16, 14, 12, 10, 8, 6, 4, 2, 0])
        #expect(offsets(1440, 60) == [1440, 480, 420, 360, 300, 240, 180, 120, 60, 0])
        // Dokładnie 10 — bez cięcia.
        #expect(offsets(45, 5) == [45, 40, 35, 30, 25, 20, 15, 10, 5, 0])
    }

    @Test func entriesSkipPastAndKeepNumbers() {
        let start = warsaw("2026-12-10", "19:30")
        let timing = ReminderTiming(leadMinutes: 15, intervalMinutes: 5)
        let all = ReminderSeries.entries(start: start, timing: timing, now: warsaw("2026-12-10", "18:00"))
        #expect(all.map(\.number) == [1, 2, 3, 4])
        #expect(all.map(\.fireDate) == [warsaw("2026-12-10", "19:15"), warsaw("2026-12-10", "19:20"), warsaw("2026-12-10", "19:25"), start])
        #expect(all.map(\.minutesBefore) == [15, 10, 5, 0])
        // Ustawione o 19:22: zostają 19:25 i 19:30 z numerami 3 i 4.
        let late = ReminderSeries.entries(start: start, timing: timing, now: warsaw("2026-12-10", "19:22"))
        #expect(late.map(\.number) == [3, 4])
        // „Teraz + 30 s”: 19:24:45 odrzuca 19:25.
        let margin = ReminderSeries.entries(start: start, timing: timing, now: warsaw("2026-12-10", "19:24").addingTimeInterval(45))
        #expect(margin.map(\.number) == [4])
    }

    /// Nic nie zostało — jedno w chwili rozpoczęcia (numer za serią); po rozpoczęciu — nic.
    @Test func singleAtStartWhenNothingLeft() {
        let start = warsaw("2026-12-10", "19:30")
        let entries = ReminderSeries.entries(start: start, timing: ReminderTiming(leadMinutes: 15), now: warsaw("2026-12-10", "19:23"))
        #expect(entries.count == 1)
        #expect(entries[0].fireDate == start)
        #expect(entries[0].number == 2)
        #expect(entries[0].minutesBefore == 0)
        #expect(ReminderSeries.entries(start: start, timing: ReminderTiming(leadMinutes: 15), now: warsaw("2026-12-10", "19:31")).isEmpty)
        #expect(ReminderSeries.leadHasPassed(start: start, timing: ReminderTiming(leadMinutes: 15), now: warsaw("2026-12-10", "19:23")))
        #expect(!ReminderSeries.leadHasPassed(start: start, timing: ReminderTiming(leadMinutes: 15), now: warsaw("2026-12-10", "19:00")))
    }

    /// Wszystkie identyfikatory serii mieszczą się w `NotificationIdentifiers.all` (do usuwania).
    @Test func identifiersCoverWholeSeries() {
        let id = UUID()
        let all = Set(NotificationIdentifiers.all(for: id))
        #expect(all.count == 11)
        for lead in ReminderScale.leadMinutes {
            for interval in ReminderScale.intervalMinutes {
                let count = ReminderSeries.offsets(ReminderTiming(leadMinutes: lead, intervalMinutes: interval)).count
                #expect(count <= ReminderSeries.maximumCount)
                #expect(all.contains(NotificationIdentifiers.reminder(id, number: count + 1)))
            }
        }
    }
}
