import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 20 — sugestia właściciela z trzeciego testu (rozszerzenie spoza wersji desktop):
/// „Pokaż wcześniejsze programy” na dzisiejszej liście, gdy dostawca ucina dzień do trwającego
/// programu (most: `can_load_earlier`, `full_day`, `earlier_count`).
@MainActor
@Suite("Wcześniejsze programy")
struct EarlierProgramsTests {
    func tvList(_ env: TestEnvironment) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: .tv, station: Stations.tvp1, day: fixtureToday), context: env.context)
    }

    /// Cała doba: „Teleexpress nocą” 05:00 przed pozycjami przykładu.
    func fullDay(earlier: Int = 1) throws -> ScheduleResult {
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let extra = (0..<earlier).map { index in
            ScheduleItem(
                providerId: "teleman", source: tv.items[0].source, day: tv.day,
                start: time(String(format: "05:%02d", index * 10)), end: nil,
                title: "Teleexpress nocą \(index + 1)", subtitle: nil
            )
        }
        return ScheduleResult(
            kind: .tv, source: tv.source, day: tv.day, items: extra + tv.items,
            canLoadEarlier: false, fullDay: true, earlierCount: earlier
        )
    }

    @Test func buttonOnlyWhenBridgeSaysTheDayIsCut() async throws {
        let env = TestEnvironment()
        let model = tvList(env)
        #expect(!model.showsEarlierButton, "przed wczytaniem")
        await model.load()
        #expect(model.canLoadEarlier)
        #expect(model.showsEarlierButton)
        #expect(model.rowFocusIDs.first == ProgramListModel.earlierButtonFocusID)
        #expect(model.preferredFocusRowID == model.rows.first?.id, "po wejściu fokus nadal na pierwszym programie")

        let radio = ProgramListModel(source: .schedule(kind: .radio, station: Stations.jedynka, day: fixtureToday), context: env.context)
        await radio.load()
        #expect(!radio.showsEarlierButton, "radio podaje cały dzień")
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        await env.mock.enqueue(.getSchedule, try .result(ScheduleResult(kind: .tv, source: tv.source, day: tv.day, items: tv.items)))
        let old = tvList(env)
        await old.load()
        #expect(!old.showsEarlierButton, "odpowiedź bez pola (most sprzed kroku 20)")
    }

    @Test func earlierProgramsGoAboveWithFocusOnNearestOne() async throws {
        let env = TestEnvironment()
        let model = tvList(env)
        await model.load()
        let previousFirst = try #require(model.rows.first?.id)
        let token = model.focusSettleToken
        env.announcer.removeAll()

        await env.mock.enqueue(.getSchedule, try .result(fullDay(earlier: 2)))
        await model.loadEarlier()
        #expect(model.rows.map(\.item.title).prefix(3) == ["Teleexpress nocą 1", "Teleexpress nocą 2", "Kawa czy herbata?"])
        #expect(model.rows.count == 5)
        #expect(env.texts == ["Wczytano wcześniejsze programy: 2."])
        #expect(!model.showsEarlierButton, "przycisk znika")
        #expect(model.showsEarlier)
        #expect(!model.rowFocusIDs.contains(ProgramListModel.earlierButtonFocusID))
        // Fokus na najbliższym wcześniejszym programie — tuż nad dotychczas pierwszym.
        #expect(model.preferredFocusRowID == model.rows[1].id)
        #expect(model.rows[2].id == previousFirst)
        #expect(model.focusSettleToken != token, "przycisk znika spod fokusu — planista przenosi fokus")
        let call = try #require(await env.mock.calls(of: .getSchedule).last)
        #expect(call.arguments["full_day"] == .bool(true))

        // „Odśwież” zachowuje wcześniejsze programy (każde wczytanie prosi o całą dobę).
        await env.mock.enqueue(.getSchedule, try .result(fullDay(earlier: 2)))
        await model.load(forceRefresh: true)
        #expect(model.rows.count == 5)
        #expect(await env.mock.calls(of: .getSchedule).last?.arguments["full_day"] == .bool(true))
        #expect(!model.showsEarlierButton)
    }

    @Test func noEarlierProgramsKeepsFocusOnFirstOne() async throws {
        let env = TestEnvironment()
        let model = tvList(env)
        await model.load()
        let first = try #require(model.rows.first?.id)
        env.announcer.removeAll()
        await env.mock.enqueue(.getSchedule, try .result(fullDay(earlier: 0)))
        await model.loadEarlier()
        #expect(env.texts == ["Brak wcześniejszych programów."])
        #expect(!model.showsEarlierButton)
        #expect(model.preferredFocusRowID == first)
    }

    @Test func errorKeepsButtonAndList() async throws {
        let env = TestEnvironment()
        let model = tvList(env)
        await model.load()
        let rows = model.rows
        env.announcer.removeAll()
        await env.mock.enqueue(.getSchedule, .fixture("error--network.json"))
        await model.loadEarlier()
        #expect(model.rows == rows)
        #expect(model.showsEarlierButton, "można spróbować jeszcze raz")
        #expect(env.texts.count == 1)
        #expect(env.texts.first?.hasPrefix("Błąd: ") == true)
        #expect(!model.isLoadingEarlier)
    }

    @Test func categoryViewAsksForFullDayToo() async throws {
        let env = TestEnvironment()
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        await env.mock.enqueue(.categorySchedule, try .result(CategorySchedule(
            categoryId: "popularne", liveOnly: false, source: tv.source, day: tv.day, items: tv.items, canLoadEarlier: true
        )))
        let model = ProgramListModel(
            source: .category(categoryId: "popularne", station: Stations.tvp1, day: fixtureToday, liveOnly: false),
            context: env.context
        )
        await model.load()
        #expect(model.showsEarlierButton)
        let full = try fullDay()
        await env.mock.enqueue(.categorySchedule, try .result(CategorySchedule(
            categoryId: "popularne", liveOnly: false, source: tv.source, day: tv.day, items: full.items,
            canLoadEarlier: false, fullDay: true, earlierCount: 1
        )))
        await model.loadEarlier()
        #expect(model.rows.count == 4)
        #expect(await env.mock.calls(of: .categorySchedule).last?.arguments["full_day"] == .bool(true))
    }

    /// Wcześniejsze programy już się zaczęły albo minęły — bez opcji przypomnienia (reguła
    /// z kroku 16a, tu dla listy z całą dobą).
    @Test func earlierProgramsHaveNoReminderOptions() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "17:10"))
        await env.service.start()
        let items = [
            reminderItem("05:00", "Teleexpress nocą", end: "06:00"),
            reminderItem("06:00", "Kawa czy herbata?", end: "17:00"),
            reminderItem("17:00", "Teleexpress", end: "17:20"),
            reminderItem("19:30", "Wiadomości", end: "20:05"),
        ]
        let candidates = ReminderCandidates.forList(items, source: .schedule(kind: .tv, station: tvp1, day: day("2026-12-10")), zone: reminderZone)
        let states = candidates.map { env.service.options(for: $0) }
        #expect(states[0].unavailability == .ended && states[0].options.isEmpty)
        #expect(states[1].unavailability == .ended && states[1].options.isEmpty)
        #expect(states[2].unavailability == .onAir && states[2].options.isEmpty)
        #expect(states[3].options.map(\.name) == ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
    }
}

/// Krok 20: warianty atrapy testów interfejsu dla wcześniejszych programów i „Pokaż więcej”.
@MainActor
@Suite("Atrapa kroku 20")
struct Krok20MockScenarioTests {
    @Test func earlierProgramsScenarioCutsTodayAndGivesFullDay() async throws {
        let plain = UITestBackend(catalog: fixtureCatalog, scenario: .standard)
        let standard = try await plain.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false)
        #expect(standard.canLoadEarlier == false, "w zwykłej atrapie bez przycisku")
        #expect(standard.items.count == 3)

        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .earlierPrograms)
        let cut = try await backend.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false)
        #expect(cut.canLoadEarlier == true)
        #expect(cut.items.map(\.title) == ["Wiadomości", "Pogoda"])
        let full = try await backend.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false, fullDay: true)
        #expect(full.items.count == 3)
        #expect(full.fullDay == true && full.earlierCount == 1 && full.canLoadEarlier == false)
    }

    @Test func showMoreScenarioAddsTwentyStations() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .searchMoreStations)
        let first = try await backend.search(query: "wiadomości", kinds: nil)
        let more = try await backend.searchMore(searchId: try #require(first.searchId))
        #expect(more.count == first.count + 24)
        #expect(more.sources.count == first.sources.count + 20)
        #expect(more.sources.contains { $0.name == "Kanał 20" && $0.count == 1 })
        #expect(more.days.first { $0.day == fixtureToday }?.count == 72)
    }
}
