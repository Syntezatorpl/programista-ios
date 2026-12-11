import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 28 — wcześniejsze dni (rozszerzenie spoza wersji desktop; propozycja właściciela
/// z 2026-12-11, „Tak, wszędzie”): „Pokaż wcześniejsze dni” na listach dni (most: `past_days`,
/// `can_load_earlier`, `earlier_count`; widok „wg kategorii”: `earlier_days`).
@MainActor
@Suite("Wcześniejsze dni")
struct EarlierDaysTests {
    /// Dni z dwoma minionymi dniami przed listą przykładu.
    func pastDayList(_ file: String, earlier: Int = 2) throws -> DayList {
        let list: DayList = try fixtureResult(file)
        let past = (1...max(earlier, 1)).reversed().map { fixtureToday.adding(days: -$0) }
        let days = earlier > 0 ? past + list.days : list.days
        return DayList(kind: list.kind, today: list.today, days: days, canLoadEarlier: false, pastDays: true, earlierCount: earlier)
    }

    @Test func rules() {
        let days = [day("2026-12-08"), day("2026-12-09")]
        let merged = EarlierDays.merged(days, earlier: [day("2026-12-07"), day("2026-12-06"), day("2026-12-08")])
        #expect(merged == [day("2026-12-06"), day("2026-12-07"), day("2026-12-08"), day("2026-12-09")])
        #expect(EarlierDays.addedCount(before: days, after: merged) == 2)
        #expect(EarlierDays.focusDay(previousFirst: day("2026-12-08"), days: merged) == day("2026-12-07"), "najbliższy miniony")
        #expect(EarlierDays.focusDay(previousFirst: day("2026-12-08"), days: days) == day("2026-12-08"), "bez minionych — dotychczas pierwszy")
        #expect(EarlierDays.focusDay(previousFirst: nil, days: merged) == day("2026-12-09"), "pusta lista przed — najbliższy dniu dzisiejszemu")
        #expect(EarlierDays.resultText(13) == "Wczytano wcześniejsze dni: 13.")
        #expect(EarlierDays.resultText(0) == "Brak wcześniejszych dni.")
        #expect(UIText.showEarlierDays == "Pokaż wcześniejsze dni")
        #expect(UIText.loadingEarlierDays == "Pobieranie wcześniejszych dni…")
        #expect(DayLabels.label(for: day("2026-12-07"), today: fixtureToday) == "Wczoraj, poniedziałek, 7 grudnia")
        #expect(DayLabels.label(for: day("2026-11-25"), today: fixtureToday) == "środa, 25 listopada")
    }

    @Test func pastDaysFieldsDecode() throws {
        let tv: DayList = try fixtureResult("list_days--tv.json")
        #expect(tv.canLoadEarlier == true && tv.pastDays == false && tv.earlierCount == 0)
        let past: DayList = try fixtureResult("list_days--tv-past.json")
        #expect(past.pastDays == true && past.earlierCount == 13 && past.canLoadEarlier == false)
        #expect(past.days.first == fixtureToday.adding(days: -13))
        let radio: StationDays = try fixtureResult("days_for_source--radio-past.json")
        #expect(radio.pastDays == true && radio.earlierCount == 1)
        let categories: TvCategories = try fixtureResult("tv_categories.json")
        #expect(categories.earlierDays?.count == 13)
        #expect(categories.earlierDays?.last == fixtureToday.adding(days: -1))
    }

    // MARK: widok „wg dni” (Telewizja, Radio, Ulubione, udogodnienia)

    @Test func byDayButtonLoadsPastDaysWithFocusOnYesterday() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        model.viewMode = .byDay
        #expect(!model.showsEarlierDaysButton, "przed wczytaniem")
        await model.load()
        #expect(model.canLoadEarlierDays)
        #expect(model.showsEarlierDaysButton)
        #expect(model.visibleRowFocusIDs.first == EarlierDays.buttonFocusID)
        #expect(model.preferredFocusRowID == "dzien:2026-12-08", "po wejściu fokus na pierwszym dniu, nie na przycisku")
        model.viewMode = .byChannel
        #expect(!model.showsEarlierDaysButton, "tylko na liście dni")
        #expect(!model.visibleRowFocusIDs.contains(EarlierDays.buttonFocusID))
        model.viewMode = .byDay
        let token = model.focusSettleToken
        env.announcer.removeAll()

        await env.mock.enqueue(.listDays, try .result(pastDayList("list_days--tv.json")))
        await model.loadEarlierDays()
        #expect(model.dayRows.map(\.accessibilityLabel).prefix(3) == [
            "niedziela, 6 grudnia", "Wczoraj, poniedziałek, 7 grudnia", "Dziś, wtorek, 8 grudnia",
        ])
        #expect(env.texts == ["Wczytano wcześniejsze dni: 2."])
        #expect(model.showsPastDays && !model.showsEarlierDaysButton, "przycisk znika")
        #expect(!model.visibleRowFocusIDs.contains(EarlierDays.buttonFocusID))
        #expect(model.preferredFocusRowID == "dzien:2026-12-07", "fokus na najbliższym minionym dniu")
        #expect(model.focusSettleToken != token, "przycisk znika spod fokusu — planista przenosi fokus")
        let call = try #require(await env.mock.calls(of: .listDays).last)
        #expect(call.arguments["past_days"] == .bool(true))
        #expect(call.arguments["kind"] == .string("tv"))

        // „Odśwież” zostawia minione dni (każde wczytanie prosi o nie).
        await env.mock.enqueue(.listDays, try .result(pastDayList("list_days--tv.json")))
        await model.load(forceRefresh: true)
        #expect(await env.mock.calls(of: .listDays).last?.arguments["past_days"] == .bool(true))
        #expect(model.dayRows.count == 16)
        #expect(!model.showsEarlierDaysButton)
    }

    @Test func withoutPastDaysListsAreAsBefore() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        model.viewMode = .byDay
        let list: DayList = try fixtureResult("list_days--radio.json")
        await env.mock.enqueue(.listDays, try .result(DayList(kind: .radio, today: list.today, days: list.days)))
        await model.load()
        #expect(!model.showsEarlierDaysButton, "odpowiedź bez pola (most sprzed kroku 28)")
        let call = try #require(await env.mock.calls(of: .listDays).last)
        #expect(call.arguments["past_days"] == nil, "bez minionych dni argumenty jak w 0.1.x")
        #expect(model.visibleRowFocusIDs == list.days.map(ScheduleBrowserModel.focusID))
    }

    @Test func noPastDaysAnnouncesAndKeepsFocusOnFirstDay() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .favorites, context: env.context)
        model.viewMode = .byDay
        await model.load()
        env.announcer.removeAll()
        await env.mock.enqueue(.listDays, try .result(pastDayList("list_days--favorites.json", earlier: 0)))
        await model.loadEarlierDays()
        #expect(env.texts == ["Brak wcześniejszych dni."])
        #expect(!model.showsEarlierDaysButton)
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")
    }

    @Test func errorKeepsButtonAndDays() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        model.viewMode = .byDay
        await model.load()
        let rows = model.dayRows
        env.announcer.removeAll()
        await env.mock.enqueue(.listDays, .fixture("error--network.json"))
        await model.loadEarlierDays()
        #expect(model.dayRows == rows)
        #expect(model.showsEarlierDaysButton, "można spróbować jeszcze raz")
        #expect(env.texts.count == 1)
        #expect(env.texts.first?.hasPrefix("Błąd: ") == true)
        #expect(!model.isLoadingEarlierDays)
    }

    @Test func startIsAnnouncedAfterDelay() async throws {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        model.viewMode = .byDay
        await model.load()
        env.announcer.removeAll()
        let gate = await env.mock.holdNext(.listDays)
        await env.mock.enqueue(.listDays, try .result(pastDayList("list_days--tv.json")))
        let task = Task { await model.loadEarlierDays() }
        await gate.waitForArrival()
        #expect(await waitUntil { model.isLoadingEarlierDays && env.texts == ["Pobieranie wcześniejszych dni…"] })
        await gate.open()
        await task.value
        #expect(env.texts == ["Pobieranie wcześniejszych dni…", "Wczytano wcześniejsze dni: 2."])
    }

    // MARK: dni stacji i stacje dnia

    @Test func stationDaysButtonAndPastDayStations() async throws {
        let env = TestEnvironment()
        let days = StationDaysModel(kind: .tv, station: Stations.tvp1, context: env.context)
        await days.loadIfNeeded()
        #expect(days.showsEarlierDaysButton)
        #expect(days.rowFocusIDs.first == EarlierDays.buttonFocusID)
        #expect(days.preferredFocusRowID == "dzien:2026-12-08")
        env.announcer.removeAll()
        let tv: StationDays = try fixtureResult("days_for_source--tv.json")
        let past = [fixtureToday.adding(days: -2), fixtureToday.adding(days: -1)]
        await env.mock.enqueue(.daysForSource, try .result(StationDays(
            kind: .tv, source: tv.source, today: tv.today, days: past + tv.days, canLoadEarlier: false, pastDays: true, earlierCount: 2
        )))
        await days.loadEarlierDays()
        #expect(env.texts == ["Wczytano wcześniejsze dni: 2."])
        #expect(!days.showsEarlierDaysButton && days.showsPastDays)
        #expect(days.preferredFocusRowID == "dzien:2026-12-07")
        #expect(await env.mock.calls(of: .daysForSource).last?.arguments["past_days"] == .bool(true))

        // Stacje minionego dnia (widok „wg dni” po „Pokaż wcześniejsze dni”): `past_days` w zapytaniu.
        let yesterday = DayStationsModel(kind: .tv, day: fixtureToday.adding(days: -1), context: env.context)
        await yesterday.loadIfNeeded()
        #expect(yesterday.title == "Wczoraj, poniedziałek, 7 grudnia")
        #expect(await env.mock.calls(of: .sourcesForDay).last?.arguments["past_days"] == .bool(true))
        let todayStations = DayStationsModel(kind: .tv, day: fixtureToday, context: env.context)
        await todayStations.loadIfNeeded()
        #expect(await env.mock.calls(of: .sourcesForDay).last?.arguments["past_days"] == nil)
    }

    @Test func stationDaysWithoutPastDaysHaveNoButton() async {
        let env = TestEnvironment()
        let days = StationDaysModel(kind: .radio, station: Stations.radio357, context: env.context)
        await days.loadIfNeeded()
        #expect(!days.showsEarlierDaysButton, "przykład: `can_load_earlier: false`")
        #expect(!days.rowFocusIDs.contains(EarlierDays.buttonFocusID))
    }

    @Test func liveFilterHidesButton() async {
        let env = TestEnvironment()
        let model = StationDaysModel(kind: .tv, station: SportStations.tvpSport, context: env.context)
        await model.loadIfNeeded()
        #expect(model.showsEarlierDaysButton)
        await model.setLiveOnly(true)
        #expect(model.isLiveActive)
        #expect(!model.showsEarlierDaysButton, "dni transmisji na żywo nie mają minionych dni")
        await model.setLiveOnly(false)
        #expect(model.showsEarlierDaysButton)
    }

    // MARK: widok „wg kategorii”

    @Test func categoryDaysAddTelemanPastDaysWithoutRequest() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let popular = try #require(screens.category(id: "popularne"))
        let tvp1 = try #require(popular.sources.first { $0.sourceId == "TVP-1" })
        let days = screens.makeStations(category: popular).makeDays(station: tvp1)
        #expect(days.showsEarlierDaysButton)
        #expect(days.rowFocusIDs.first == EarlierDays.buttonFocusID)
        #expect(days.dayRows.count == 14)
        let calls = await env.mock.callCount(of: .tvCategories)
        let token = days.focusSettleToken
        env.announcer.removeAll()

        days.loadEarlierDays()
        #expect(days.dayRows.count == 27)
        #expect(days.dayRows.first?.day == fixtureToday.adding(days: -13))
        #expect(env.texts == ["Wczytano wcześniejsze dni: 13."])
        #expect(!days.showsEarlierDaysButton)
        #expect(days.preferredFocusRowID == "dzien:2026-12-07")
        #expect(days.focusSettleToken != token)
        #expect(await env.mock.callCount(of: .tvCategories) == calls, "dni przychodzą z listą kategorii")
        #expect(days.makeProgramList(day: day("2026-12-07")).source == .category(
            categoryId: "popularne", station: tvp1, day: day("2026-12-07"), liveOnly: false
        ))
    }

    @Test func sportCategoryWithLiveFilterHasNoButton() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let sport = try #require(screens.category(id: "sport"))
        let stations = screens.makeStations(category: sport)
        await stations.setLiveOnly(true)
        let tvpSport = try #require(stations.stationRows(filter: "").first?.station)
        let days = stations.makeDays(station: tvpSport)
        #expect(!days.showsEarlierDaysButton)
        #expect(days.rowFocusIDs == ["dzien:2026-12-08", "dzien:2026-12-09"])
    }

    // MARK: przypomnienia

    /// Programy minionych dni już się odbyły — bez opcji przypomnienia (zabezpieczenie z kroku 16a,
    /// `ReminderUnavailability.ended`).
    @Test func pastDayProgramsHaveNoReminderOptions() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "17:10"))
        await env.service.start()
        let items = [
            reminderItem("06:00", "Kawa czy herbata?", day: "2026-12-09", end: "08:00"),
            reminderItem("23:30", "Film", day: "2026-12-09", end: "01:10"),
        ]
        let yesterday = day("2026-12-09")
        let candidates = ReminderCandidates.forList(items, source: .schedule(kind: .tv, station: tvp1, day: yesterday), zone: reminderZone)
        let states = candidates.map { env.service.options(for: $0) }
        #expect(states.allSatisfy { $0.unavailability == .ended && $0.options.isEmpty })
    }
}

/// Krok 28: wariant atrapy testów interfejsu dla wcześniejszych dni.
@MainActor
@Suite("Atrapa kroku 28")
struct Krok28MockScenarioTests {
    @Test func standardScenarioHasNoButton() async throws {
        let plain = UITestBackend(catalog: fixtureCatalog, scenario: .standard)
        let days = try await plain.listDays(kind: .tv, forceRefresh: false)
        #expect(days.canLoadEarlier == false, "w zwykłej atrapie bez przycisku — transkrypty jak w 0.1.x")
        #expect(days.days.count == 14)
        let station = try await plain.daysForSource(kind: .tv, source: Stations.tvp1, forceRefresh: false)
        #expect(station.canLoadEarlier == false)
        let categories = try await plain.tvCategories(forceRefresh: false)
        #expect(categories.earlierDays == [])
    }

    @Test func earlierDaysScenarioAddsTwoDays() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .earlierDays)
        let days = try await backend.listDays(kind: .radio, forceRefresh: false)
        #expect(days.canLoadEarlier == true)
        let past = try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: true)
        #expect(past.days.prefix(2) == [day("2026-12-06"), day("2026-12-07")])
        #expect(past.days.count == days.days.count + 2)
        #expect(past.pastDays == true && past.earlierCount == 2 && past.canLoadEarlier == false)
        let station = try await backend.daysForSource(kind: .tv, source: Stations.tvp1, forceRefresh: false, pastDays: true)
        #expect(station.days.first == day("2026-12-06"))
        let categories = try await backend.tvCategories(forceRefresh: false)
        #expect(categories.earlierDays == [day("2026-12-06"), day("2026-12-07")])
    }

    @Test func pastFixturesOnlyForPastRequests() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        let jedynka = try await backend.daysForSource(kind: .radio, source: Stations.jedynka, forceRefresh: false)
        #expect(jedynka.pastDays == false, "zwykłe wywołanie nie dostaje przykładu z minionymi dniami")
        let past = try await backend.daysForSource(kind: .radio, source: Stations.jedynka, forceRefresh: false, pastDays: true)
        #expect(past.pastDays == true)
    }
}
