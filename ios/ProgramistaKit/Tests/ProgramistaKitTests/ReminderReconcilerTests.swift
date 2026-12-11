import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: uzgadnianie z ramówką (sekcja 6.6)")
struct ReminderReconcilerTests {
    private let reminder = makeReminder(tvCandidate(reminderItem("19:30")))

    private func reconcile(_ items: [ScheduleItem], _ reminder: Reminder? = nil) -> ReminderReconciler.Outcome {
        ReminderReconciler.reconcile(reminder ?? self.reminder, lists: [items], zone: reminderZone)
    }

    /// Reguła 1: ten sam tytuł (po normalizacji) i ta sama godzina.
    @Test func sameTitleSameTime() {
        #expect(reconcile([reminderItem("19:00", "Teleexpress"), reminderItem("19:30", "  wiadomości. ")]) == .matches)
    }

    /// Reguła 2: zmiana godziny w oknie ±3 godzin; przy kilku kandydatach — najbliższy.
    @Test func timeChangedNearest() {
        let outcome = reconcile([reminderItem("17:00"), reminderItem("19:35"), reminderItem("21:00")])
        #expect(outcome == .timeChanged(item: reminderItem("19:35"), broadcastDay: day("2026-12-10"), startDate: warsaw("2026-12-10", "19:35")))
        // Poza oknem 3 godzin — nie ta sama emisja.
        #expect(reconcile([reminderItem("23:00")]) == .missing)
        // Dokładnie 3 godziny — jeszcze w oknie.
        if case .timeChanged = reconcile([reminderItem("22:30")]) {} else { Issue.record("oczekiwano zmiany godziny") }
    }

    /// Reguła 3: ta sama godzina, inny tytuł.
    @Test func otherTitleAtSameTime() {
        #expect(reconcile([reminderItem("19:30", "Sport")]) == .otherTitle("Sport"))
    }

    /// Reguła 4: brak programu.
    @Test func missingProgram() {
        #expect(reconcile([reminderItem("06:00", "Kawa czy herbata?")]) == .missing)
        #expect(reconcile([]) == .missing)
    }

    /// Zmiana godziny przez północ (ramówka „dnia telewizyjnego”).
    @Test func timeChangedAcrossMidnight() {
        let night = makeReminder(ReminderCandidates.forList(
            [reminderItem("23:05", "Film", day: "2026-12-09"), reminderItem("23:50", "Noc", day: "2026-12-09")],
            source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-09")), zone: reminderZone
        )[1])
        let outcome = ReminderReconciler.reconcile(night, lists: [[reminderItem("23:05", "Film", day: "2026-12-09"), reminderItem("00:15", "Noc", day: "2026-12-09")]], zone: reminderZone)
        #expect(outcome == .timeChanged(item: reminderItem("00:15", "Noc", day: "2026-12-09"), broadcastDay: day("2026-12-10"), startDate: warsaw("2026-12-10", "00:15")))
    }

    /// Wynik nanosi się na przypomnienie; adnotacja „godzina zmieniona z …” zostaje.
    @Test func applyingOutcomes() {
        let now = warsaw("2026-12-10", "12:00")
        let moved = ReminderReconciler.applying(
            .timeChanged(item: reminderItem("19:35"), broadcastDay: day("2026-12-10"), startDate: warsaw("2026-12-10", "19:35")),
            to: reminder, replacementSource: .schedule(kind: .tv), now: now
        )
        #expect(moved.start == time("19:35"))
        #expect(moved.startDate == warsaw("2026-12-10", "19:35"))
        #expect(moved.check == ReminderCheck(date: now, result: .timeChanged(from: time("19:30"))))
        #expect(moved.check?.annotation == "godzina zmieniona z 19:30")
        #expect(moved.id == reminder.id)

        let later = warsaw("2026-12-10", "13:00")
        let confirmed = ReminderReconciler.applying(.matches, to: moved, replacementSource: nil, now: later)
        #expect(confirmed.check == ReminderCheck(date: later, result: .timeChanged(from: time("19:30"))))

        let movedTwice = ReminderReconciler.applying(
            .timeChanged(item: reminderItem("19:40"), broadcastDay: day("2026-12-10"), startDate: warsaw("2026-12-10", "19:40")),
            to: moved, replacementSource: nil, now: later
        )
        #expect(movedTwice.check?.result == .timeChanged(from: time("19:30")))

        let back = ReminderReconciler.applying(
            .timeChanged(item: reminderItem("19:30"), broadcastDay: day("2026-12-10"), startDate: warsaw("2026-12-10", "19:30")),
            to: moved, replacementSource: nil, now: later
        )
        #expect(back.check?.result == .matches)

        #expect(ReminderReconciler.applying(.otherTitle("Sport"), to: reminder, replacementSource: nil, now: now).check?.annotation == "w ramówce jest teraz: Sport")
        #expect(ReminderReconciler.applying(.missing, to: reminder, replacementSource: nil, now: now).check?.annotation == "nie ma w aktualnej ramówce")
        #expect(ReminderCheck(date: now, result: .unverified).annotation == "nie sprawdzono w ramówce")
    }

    /// Zapytania: ramówka stacji z klucza; Ulubione — ramówka stacji Telewizji lub Radia;
    /// kategoria — `category_schedule`; „Teraz w TV” przed 6:00 — także poprzedni dzień.
    @Test func queriesForReminders() {
        #expect(ReminderReconciler.queries(for: reminder) == [.schedule(kind: .tv, station: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), day: day("2026-12-10"))])

        let favoritesStation = Station(
            providerId: "favorites", sourceId: #"{"k":"radio","p":"polskieradio","s":"jedynka"}"#, name: "Radio: Polskie Radio Jedynka",
            favorite: FavoriteEntry(kind: .radio, providerId: "polskieradio", sourceId: "jedynka", name: "Polskie Radio Jedynka")
        )
        let favorite = makeReminder(ReminderCandidates.forList(
            [reminderItem("09:00", "Lato z radiem", station: favoritesStation)],
            source: .schedule(kind: .favorites, station: favoritesStation, day: day("2026-12-10")), zone: reminderZone
        )[0])
        #expect(ReminderReconciler.queries(for: favorite) == [.schedule(kind: .radio, station: Station(providerId: "polskieradio", sourceId: "jedynka", name: "Polskie Radio Jedynka"), day: day("2026-12-10"))])

        let category = makeReminder(ReminderCandidates.forList([reminderItem("19:30")], source: .category(categoryId: "sport", station: tvp1, day: day("2026-12-10"), liveOnly: true), zone: reminderZone)[0])
        #expect(ReminderReconciler.queries(for: category) == [.category(categoryId: "sport", station: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), day: day("2026-12-10"))])

        let early = makeReminder(ReminderCandidates.forNowTv(
            NowTvItem(source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), start: time("00:30"), end: nil,
                      title: "Film", isCurrent: false, status: "Za chwilę", summary: ""),
            now: warsaw("2026-12-10", "23:00"), zone: reminderZone
        ))
        #expect(ReminderReconciler.queries(for: early).map(\.day) == [day("2026-12-11"), day("2026-12-10")])
    }
}
