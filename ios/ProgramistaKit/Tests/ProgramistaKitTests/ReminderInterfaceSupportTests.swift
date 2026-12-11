import Foundation
import Testing

@testable import ProgramistaKit

// Krok 16b: dodatki pakietu dla interfejsu przypomnień (`ReminderInterfaceSupport.swift`).

@MainActor
@Suite("Przypomnienia: dodatki dla interfejsu (krok 16b)")
struct ReminderInterfaceSupportTests {
    private let wiadomosci = tvCandidate(reminderItem("19:30", end: "20:05"))

    /// Szczegóły otwierane z listy przypomnień i z powiadomienia: kandydat z zapisanego
    /// przypomnienia wskazuje to samo przypomnienie i daje te same opcje co wiersz programu.
    @Test func candidateForReminderMatchesReminder() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        let result = await env.service.quickAdd(wiadomosci)
        let id = try #require(result.reminderID)
        let reminder = try #require(env.service.reminder(id: id))
        let candidate = env.service.candidate(for: reminder)
        #expect(env.service.reminder(for: candidate)?.id == id)
        #expect(candidate.programKey == wiadomosci.programKey)
        #expect(candidate.startDate == warsaw("2026-12-10", "19:30"))
        #expect(candidate.endDate == warsaw("2026-12-10", "20:05"))
        #expect(candidate.stationName == "TVP 1")
        let options = env.service.options(for: candidate)
        #expect(options.hasReminder)
        #expect(options.options.map(\.kind) == [.remove, .change])
        let details = try #require(env.service.detailsState(for: candidate))
        #expect(details.heading == "Przypomnienie")
        #expect(details.reminderID == id)
        #expect(details.options.map(\.name) == ["Usuń przypomnienie", "Edytuj przypomnienie…"])
        // Ten sam kandydat z pakietu bez usługi.
        #expect(ReminderCandidates.forReminder(reminder, zone: reminderZone) == candidate)
    }

    /// Kandydaci listy i „Teraz w TV” w strefie i chwili usługi.
    @Test func serviceCandidatesUseServiceZoneAndClock() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "19:00"))
        let items = [reminderItem("18:00", "Teleexpress", end: "19:30"), reminderItem("19:30", end: "20:05")]
        let candidates = env.service.candidates(for: items, source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-10")), showsLiveOnly: false)
        #expect(candidates.count == 2)
        #expect(candidates.map(\.startDate) == [warsaw("2026-12-10", "18:00"), warsaw("2026-12-10", "19:30")])
        #expect(env.service.options(for: candidates[0]).options.isEmpty)
        #expect(env.service.options(for: candidates[0]).unavailability == .onAir)
        #expect(env.service.options(for: candidates[1]).options.map(\.name) == ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        let upcoming = NowTvItem(
            source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"),
            start: time("19:30"), end: time("20:05"), title: "Wiadomości", isCurrent: false,
            status: "Za chwilę", summary: ""
        )
        let nowTv = env.service.candidate(forNowTv: upcoming)
        #expect(nowTv.startDate == warsaw("2026-12-10", "19:30"))
        #expect(env.service.options(for: nowTv).options.count == 2)
    }

    // MARK: ustawienia testów interfejsu

    @Test func uiTestReminderOptions() throws {
        let none = UITestReminderOptions(environment: [:])
        #expect(none.notifications == .notDetermined)
        #expect(none.now == nil)
        let today = CalendarDay(year: 2026, month: 12, day: 8)!
        #expect(UITestReminderOptions.defaultNow(today: today, zone: reminderZone) == warsaw("2026-12-08", "19:00"))
        #expect(none.resolvedNow(today: today, zone: reminderZone) == warsaw("2026-12-08", "19:00"))

        let set = UITestReminderOptions(environment: [
            "PROGRAMISTA_UI_POWIADOMIENIA": "brak-decyzji-odmowa",
            "PROGRAMISTA_UI_TERAZ": "2026-12-08T20:00:00+01:00",
        ])
        #expect(set.notifications == .notDeterminedThenDenied)
        #expect(set.now == warsaw("2026-12-08", "20:00"))
        #expect(set.resolvedNow(today: today, zone: reminderZone) == warsaw("2026-12-08", "20:00"))

        let modes: [(String, UITestNotificationsMode, NotificationAuthorization?, NotificationAuthorization)] = [
            ("zgoda", .authorized, .authorized, .authorized),
            ("odmowa", .denied, .denied, .authorized),
            ("brak-decyzji", .notDetermined, .notDetermined, .authorized),
            ("brak-decyzji-odmowa", .notDeterminedThenDenied, .notDetermined, .denied),
            ("system", .system, nil, .authorized),
        ]
        for (raw, mode, authorization, answer) in modes {
            let options = UITestReminderOptions(environment: ["PROGRAMISTA_UI_POWIADOMIENIA": raw])
            #expect(options.notifications == mode)
            #expect(mode.authorization == authorization)
            #expect(mode.answer == answer)
        }
        #expect(UITestNotificationsMode.allCases.count == modes.count)
        // Nieznana wartość — domyślna.
        #expect(UITestReminderOptions(environment: ["PROGRAMISTA_UI_POWIADOMIENIA": "inne"]).notifications == .notDetermined)
    }

    @Test func uiTestRequestKinds() throws {
        let plan = UITestRequest(id: 7, kind: .notificationPlan)
        let planText = String(decoding: try JSONEncoder().encode(plan), as: UTF8.self)
        #expect(planText.contains("\"rodzaj\":\"plan-powiadomien\""))
        let response = UITestRequest(id: 8, kind: .notificationResponse, element: "pierwsze", action: "stop")
        let data = try JSONEncoder().encode(response)
        #expect(String(decoding: data, as: UTF8.self).contains("\"rodzaj\":\"powiadomienie\""))
        #expect(try JSONDecoder().decode(UITestRequest.self, from: data) == response)
        let adjust = UITestRequest(id: 9, kind: .adjust, element: "leadSlider", action: "minus")
        #expect(String(decoding: try JSONEncoder().encode(adjust), as: UTF8.self).contains("\"rodzaj\":\"dostosuj\""))
        let probe = UITestRequest(id: 10, kind: .notificationProbe)
        #expect(String(decoding: try JSONEncoder().encode(probe), as: UTF8.self).contains("\"rodzaj\":\"proba-powiadomien\""))
    }

    // MARK: stan sprawdzania w tle

    @Test func backgroundStatusTexts() async {
        let env = ReminderEnvironment()
        await env.service.start()
        #expect(env.service.backgroundStatusText(refreshAvailable: true) == "Ramówka przypomnień nie była jeszcze sprawdzana w tle.")
        #expect(env.service.backgroundStatusText(refreshAvailable: false)
            == "Odświeżanie w tle jest wyłączone w Ustawieniach. Ramówka jest sprawdzana tylko przy otwartej aplikacji.")

        _ = await env.service.quickAdd(wiadomosci)
        await env.mock.enqueue(.getSchedule, try! env.scheduleResponse([reminderItem("19:40")]))
        _ = await env.service.performBackgroundRefresh()
        let text = env.service.backgroundStatusText(refreshAvailable: true)
        #expect(text.hasPrefix("Ostatnie sprawdzanie w tle: dziś, "))
        #expect(text.hasSuffix(", 08:00. Sprawdzone przypomnienia: 1. Zmienione godziny: 1."))
        let both = env.service.backgroundStatusText(refreshAvailable: false)
        #expect(both.hasPrefix("Odświeżanie w tle jest wyłączone w Ustawieniach."))
        #expect(both.contains("Ostatnie sprawdzanie w tle: dziś, "))
    }

    @Test func backgroundLastRunText() {
        #expect(ReminderText.backgroundLastRun(when: "dziś, czwartek, 10 grudnia, 14:05", checked: 3, changed: 0, failedQueries: 0, interrupted: false)
            == "Ostatnie sprawdzanie w tle: dziś, czwartek, 10 grudnia, 14:05. Sprawdzone przypomnienia: 3.")
        let full = ReminderText.backgroundLastRun(
            when: "wczoraj, środa, 9 grudnia, 23:59", checked: 2, changed: 1, failedQueries: 2, interrupted: true
        )
        #expect(full == "Ostatnie sprawdzanie w tle: wczoraj, środa, 9 grudnia, 23:59. Sprawdzone przypomnienia: 2. "
            + "Zmienione godziny: 1. Nieudane zapytania: 2. Przerwane przez system.")
        for text in [full, ReminderText.backgroundNever, ReminderText.backgroundUnavailable, ReminderText.backgroundHeading] {
            #expect(text.count <= 160)
            #expect(!text.unicodeScalars.contains { $0.properties.isEmojiPresentation })
        }
    }
}

@MainActor
@Suite("Przypomnienia: przykłady atrapy testów interfejsu (krok 16b)")
struct ReminderUITestSampleTests {
    @Test func sampleFileGivesListWithTwoDays() async throws {
        #expect(UITestReminderOptions.seedsSample(["PROGRAMISTA_UI_PRZYPOMNIENIA": "przyklad"]))
        #expect(!UITestReminderOptions.seedsSample([:]))
        let directory = reminderTemporaryDirectory()
        let today = CalendarDay(year: 2026, month: 12, day: 8)!
        let now = warsaw("2026-12-08", "19:00")
        let file = UITestReminderOptions.sampleFile(today: today, now: now, zone: reminderZone)
        #expect(file.reminders.count == 3)
        try ReminderStore(directory: directory).save(file)

        let base = TestEnvironment(today: today)
        let scheduler = InMemoryNotificationScheduler(authorization: .authorized)
        let service = RemindersService(
            context: base.context, store: ReminderStore(directory: directory), scheduler: scheduler, zone: reminderZone,
            now: { now }, deviceOffset: { PolishTimeZone.builtIn.secondsFromGMT(at: $0) }
        )
        await service.start()
        #expect(service.reminders.map(\.title) == ["Wiadomości", "Pogoda", "Kawa czy herbata?"])
        let list = RemindersListModel(service: service)
        #expect(list.sections.map(\.header) == ["Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia"])
        #expect(list.sections[0].rows.map(\.accessibilityLabel) == [
            "19:30, Wiadomości, TVP 1, 15 minut przed",
            "20:05, Pogoda, TVP 1, 30 minut przed, potem co 10 minut, godzina zmieniona z 20:00",
        ])
        #expect(list.sections[1].rows.map(\.accessibilityLabel) == ["06:00, Kawa czy herbata?, TVP 1, 15 minut przed, nie ma w aktualnej ramówce"])
        // Plan: Wiadomości 19:15, Pogoda 19:35, 19:45, 19:55, 20:05, Kawa jutro 05:45 — bez ogłoszeń.
        #expect(await scheduler.pendingSorted.count == 6)
        #expect(base.texts.isEmpty)
        // Ten sam program z listy atrapy ma przypomnienie (klucz programu jak z ekranu Telewizji).
        let fixtureItem = reminderItem("19:30", "Wiadomości", day: "2026-12-08", end: "20:05", subtitle: "magazyn informacyjny")
        let candidate = ReminderCandidates.forList([fixtureItem], source: .schedule(kind: .tv, station: tvp1, day: today), zone: reminderZone)[0]
        #expect(service.options(for: candidate).hasReminder)
    }
}
