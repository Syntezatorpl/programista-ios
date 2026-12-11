import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 16a: sprawdzanie ramówek w tle (decyzja właściciela 13, 2026-12-10: „Tak”; projekt, 6.6).
@Suite("Przypomnienia: planista sprawdzania w tle (sekcja 6.6)")
struct ReminderBackgroundPlannerTests {
    private let now = warsaw("2026-12-10", "08:00")
    private let polsat = Station(providerId: "teleman", sourceId: "Polsat", name: "Polsat")

    private func reminder(_ start: String, _ title: String, day: String = "2026-12-10", station: Station = tvp1, checked: Date? = nil) -> Reminder {
        var reminder = makeReminder(tvCandidate(reminderItem(start, title, day: day, station: station), station: station))
        if let checked {
            reminder.check = ReminderCheck(date: checked, result: .matches)
        }
        return reminder
    }

    /// Od najbliższej emisji; bez powtórzeń zapytań (ta sama stacja i dzień); bez programów
    /// minionych, spoza horyzontu i sprawdzonych niedawno.
    @Test func planOrderAndFilters() {
        let late = reminder("21:00", "Film")
        let early = reminder("19:30", "Wiadomości")
        let sameList = reminder("20:05", "Pogoda")
        let other = reminder("19:50", "Wydarzenia", station: polsat)
        let past = reminder("07:00", "Poranek")
        let far = reminder("19:30", "Za dwa tygodnie", day: "2026-12-24")
        let fresh = reminder("22:00", "Sprawdzony", day: "2026-12-11", checked: warsaw("2026-12-10", "05:00"))
        let stale = reminder("22:00", "Dawno sprawdzony", day: "2026-12-12", checked: warsaw("2026-12-10", "01:00"))
        let plan = BackgroundRefreshPlanner.plan(reminders: [late, early, sameList, other, past, far, fresh, stale], now: now)
        #expect(plan.reminderIDs == [early.id, other.id, sameList.id, late.id, stale.id])
        #expect(plan.queries == [
            .schedule(kind: .tv, station: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), day: day("2026-12-10")),
            .schedule(kind: .tv, station: Station(providerId: "teleman", sourceId: "Polsat", name: "Polsat"), day: day("2026-12-10")),
            .schedule(kind: .tv, station: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), day: day("2026-12-12")),
        ])
        #expect(plan.deferredCount == 0)
    }

    /// Limit pracy na jedno uruchomienie: reszta czeka na następne.
    @Test func planRespectsQueryLimit() {
        let reminders = (0..<5).map { index in
            reminder("19:30", "Program \(index)", day: day("2026-12-10").adding(days: index).iso)
        }
        let plan = BackgroundRefreshPlanner.plan(reminders: reminders, now: now, options: BackgroundRefreshOptions(maximumQueries: 3))
        #expect(plan.queries.count == 3)
        #expect(plan.reminderIDs == Array(reminders.prefix(3).map(\.id)))
        #expect(plan.deferredCount == 2)
    }

    /// „Teraz w TV” przed 6:00 ma dwa zapytania — wchodzi tylko z kompletem.
    @Test func planKeepsAllQueriesOfReminder() {
        let night = makeReminder(ReminderCandidates.forNowTv(
            NowTvItem(source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), start: time("00:30"), end: nil,
                      title: "Film", isCurrent: false, status: "Za chwilę", summary: ""),
            now: warsaw("2026-12-10", "23:00"), zone: reminderZone
        ))
        let first = reminder("23:30", "Wcześniej", station: polsat)
        let plan = BackgroundRefreshPlanner.plan(reminders: [night, first], now: warsaw("2026-12-10", "22:00"), options: BackgroundRefreshOptions(maximumQueries: 2))
        #expect(plan.reminderIDs == [first.id])
        #expect(plan.deferredCount == 1)
    }

    /// Następne uruchomienie: nie wcześniej niż za godzinę; wszystko świeże — gdy pierwsze
    /// przypomnienie się zestarzeje albo wejdzie w horyzont; nic przed emisją — brak żądania.
    @Test func nextEarliestBegin() {
        let options = BackgroundRefreshOptions()
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [], now: now, options: options) == nil)
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [reminder("07:00", "Minął")], now: now, options: options) == nil)
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [reminder("19:30", "Nowy")], now: now, options: options)
            == warsaw("2026-12-10", "09:00"))
        let fresh = reminder("22:00", "Świeży", day: "2026-12-11", checked: warsaw("2026-12-10", "07:30"))
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [fresh], now: now, options: options) == warsaw("2026-12-10", "13:30"))
        let far = reminder("19:30", "Daleko", day: "2026-12-20")
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [far], now: now, options: options) == warsaw("2026-12-13", "19:30"))
        // Sprawdzony niedawno i zaczyna się, zanim się zestarzeje — bez żądania.
        let soon = reminder("10:00", "Za chwilę", checked: warsaw("2026-12-10", "07:55"))
        #expect(BackgroundRefreshPlanner.nextEarliestBegin(reminders: [soon], now: now, options: options) == nil)
    }

    @Test func systemConstants() {
        #expect(BackgroundRefreshIdentifiers.task == "io.github.syntezatorpl.programista.przypomnienia.odswiezanie")
        #expect(BackgroundRefreshIdentifiers.backgroundMode == "fetch")
        #expect(BackgroundRefreshIdentifiers.permittedIdentifiersKey == "BGTaskSchedulerPermittedIdentifiers")
        #expect(BackgroundRefreshIdentifiers.backgroundModesKey == "UIBackgroundModes")
    }
}

@MainActor
@Suite("Przypomnienia: sprawdzanie w tle w usłudze (sekcja 6.6)")
struct ReminderBackgroundServiceTests {
    private let wiadomosci = tvCandidate(reminderItem("19:30"))

    /// Uruchomienie w tle: zmiana godziny bez ogłoszeń, nowy plan powiadomień, stan w pliku,
    /// następne żądanie.
    @Test func backgroundRunAppliesChanges() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        // Przejście w tło zgłasza żądanie (przypomnienie niesprawdzone — za godzinę).
        await env.service.appDidEnterBackground()
        #expect(await env.background.current?.earliestBeginDate == warsaw("2026-12-10", "09:00"))
        env.base.announcer.removeAll()
        await env.mock.enqueue(.getSchedule, try env.scheduleResponse([reminderItem("19:40")]))
        let result = await env.service.performBackgroundRefresh()
        #expect(result.checked == 1)
        #expect(result.changed == 1)
        #expect(result.failedQueries == 0)
        #expect(!result.interrupted)
        #expect(env.texts.isEmpty)
        #expect(env.service.reminders[0].start == time("19:40"))
        #expect(await env.scheduler.pendingSorted.map(\.fireDate) == [warsaw("2026-12-10", "19:25")])
        // Sprawdzone teraz — następne, gdy się zestarzeje (6 godzin).
        #expect(result.nextRequest?.earliestBeginDate == warsaw("2026-12-10", "14:00"))
        #expect(await env.background.current == result.nextRequest)
        let saved = env.store.load(zone: reminderZone).file
        #expect(saved.backgroundRefresh == BackgroundRefreshState(
            lastStarted: warsaw("2026-12-10", "08:00"), lastFinished: warsaw("2026-12-10", "08:00"),
            checked: 1, failedQueries: 0, changed: 1, interrupted: false
        ))
        #expect(env.service.backgroundState.checked == 1)
    }

    /// Błąd zapytania: przypomnienie bez zmian i bez adnotacji; liczba błędów w stanie.
    @Test func backgroundRunWithFailure() async {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        await env.mock.enqueue(.getSchedule, .error(BridgeError(code: .network, message: "Brak sieci.")))
        let result = await env.service.performBackgroundRefresh()
        #expect(result.checked == 0)
        #expect(result.failedQueries == 1)
        #expect(env.service.reminders[0].check == nil)
        // Nadal niesprawdzone — następna próba za godzinę.
        #expect(result.nextRequest?.earliestBeginDate == warsaw("2026-12-10", "09:00"))
    }

    /// Czas minął (albo system zakończył zadanie): bez zapytań, uruchomienie przerwane.
    @Test func backgroundRunPastDeadline() async {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        let result = await env.service.performBackgroundRefresh(deadline: warsaw("2026-12-10", "07:59"))
        #expect(result.interrupted)
        #expect(result.checked == 0)
        #expect(await env.mock.callCount(of: .getSchedule) == 0)
        #expect(env.service.backgroundState.interrupted)
    }

    /// Limit pracy: część w tym uruchomieniu, reszta w następnym (za godzinę).
    @Test func backgroundRunHonoursLimit() async throws {
        let env = ReminderEnvironment(backgroundOptions: BackgroundRefreshOptions(maximumQueries: 1, concurrentQueries: 1))
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        _ = await env.service.quickAdd(tvCandidate(reminderItem("09:00", "Kawa", day: "2026-12-11")))
        await env.mock.setDefault(.getSchedule, try env.scheduleResponse([reminderItem("19:30")]))
        let result = await env.service.performBackgroundRefresh()
        #expect(result.checked == 1)
        #expect(await env.mock.callCount(of: .getSchedule) == 1)
        #expect(env.service.reminders.first { $0.title == "Wiadomości" }?.check?.result == .matches)
        #expect(env.service.reminders.first { $0.title == "Kawa" }?.check == nil)
        #expect(result.nextRequest?.earliestBeginDate == warsaw("2026-12-10", "09:00"))
    }

    /// Bez przypomnień przed emisją — żądanie anulowane; przejście w tło zgłasza je ponownie.
    @Test func schedulingFollowsReminders() async {
        let env = ReminderEnvironment()
        await env.service.start()
        #expect(await env.background.current == nil)
        let id = try! #require(await env.service.quickAdd(wiadomosci).reminderID)
        await env.service.appDidEnterBackground()
        #expect(await env.background.current != nil)
        _ = await env.service.remove(id)
        await env.service.appDidEnterBackground()
        #expect(await env.background.current == nil)
        #expect(await env.background.cancelCount >= 1)
        #expect(env.service.backgroundRefreshRequest() == nil)
    }

    /// Stan w pliku: pole `odswiezanie_w_tle` z datami czasu polskiego.
    @Test func stateInFile() throws {
        let store = ReminderStore(directory: reminderTemporaryDirectory())
        let state = BackgroundRefreshState(lastStarted: warsaw("2026-12-10", "03:00"), lastFinished: warsaw("2026-12-10", "03:00"), checked: 2, failedQueries: 1, changed: 0, interrupted: true)
        try store.save(ReminderFile(backgroundRefresh: state))
        let json = try JSONValue(data: Data(contentsOf: store.fileURL))
        #expect(json["odswiezanie_w_tle"]?["ostatni_start"] == JSONValue.string("2026-12-10T03:00:00+01:00"))
        #expect(json["odswiezanie_w_tle"]?["bledy"] == JSONValue.number(1))
        #expect(json["odswiezanie_w_tle"]?["przerwane"] == JSONValue.bool(true))
        #expect(store.load(zone: reminderZone).file.backgroundRefresh == state)
        // Plik bez pola — brak stanu.
        try store.save(ReminderFile())
        #expect(store.load(zone: reminderZone).file.backgroundRefresh == nil)
    }
}
