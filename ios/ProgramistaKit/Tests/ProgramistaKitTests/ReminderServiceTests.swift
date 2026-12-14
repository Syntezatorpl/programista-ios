import Foundation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Przypomnienia: usługa (sekcja 9.1)")
struct ReminderServiceTests {
    private let wiadomosci = tvCandidate(reminderItem("19:30"))

    // MARK: ustawianie

    @Test func quickAddSchedulesAndAnnounces() async {
        let env = ReminderEnvironment(authorization: .notDetermined, answer: .authorized)
        await env.service.start()
        let result = await env.service.quickAdd(wiadomosci)
        #expect(result.status == .done)
        #expect(result.announcement == "Ustawiono przypomnienie: Wiadomości, 15 minut przed.")
        #expect(env.texts == ["Ustawiono przypomnienie: Wiadomości, 15 minut przed."])
        // Zgoda dopiero przy pierwszym przypomnieniu (sekcja 6.1), jeden raz.
        #expect(await env.scheduler.requestCount == 1)
        #expect(env.service.authorization == .authorized)
        let id = try! #require(result.reminderID)
        #expect(await env.pendingIDs() == [NotificationIdentifiers.reminder(id, number: 1)])
        // Stan wiersza i opcje.
        let options = env.service.options(for: wiadomosci)
        #expect(options.hasReminder)
        #expect(options.stateText == "z przypomnieniem")
        #expect(options.options.map(\.name) == ["Usuń przypomnienie", "Edytuj przypomnienie…"])
        #expect(env.service.rowLabel("19:30, Wiadomości", for: wiadomosci) == "19:30, Wiadomości, z przypomnieniem")
        // Drugie ustawienie tego samego programu — bez duplikatu.
        #expect(await env.service.quickAdd(wiadomosci).status == .alreadySet)
        #expect(env.service.reminders.count == 1)
        _ = await env.service.quickAdd(tvCandidate(reminderItem("20:05", "Pogoda")))
        #expect(await env.scheduler.requestCount == 1)
    }

    @Test func addWithRepeatsAndCustomTiming() async {
        let env = ReminderEnvironment()
        await env.service.start()
        let result = await env.service.add(wiadomosci, timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        #expect(result.announcement == "Ustawiono przypomnienie: Wiadomości, 15 minut przed, potem co 5 minut.")
        #expect(await env.scheduler.pendingSorted.map(\.fireDate) == [
            warsaw("2026-12-10", "19:15"), warsaw("2026-12-10", "19:20"), warsaw("2026-12-10", "19:25"), warsaw("2026-12-10", "19:30"),
        ])
        #expect(env.service.reminders[0].customTiming == ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
    }

    /// Czas z suwaka już minął — ogłoszenie z czasem do rozpoczęcia, jedno powiadomienie w chwili S.
    @Test func lateAddAnnouncesTimeToStart() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "19:23"))
        await env.service.start()
        let result = await env.service.quickAdd(wiadomosci)
        #expect(result.announcement == "Ustawiono przypomnienie: Wiadomości. Program rozpocznie się za 7 minut.")
        #expect(await env.scheduler.pendingSorted.map(\.fireDate) == [warsaw("2026-12-10", "19:30")])
        #expect(await env.scheduler.pendingSorted.first?.body == "TVP 1, 19:30, rozpoczyna się teraz.")
    }

    /// Odmowa zgody: przypomnienie zapisane i zaplanowane, okno tylko za pierwszym razem, potem ogłoszenie.
    @Test func deniedAuthorization() async {
        let env = ReminderEnvironment(authorization: .notDetermined, answer: .denied)
        await env.service.start()
        let first = await env.service.quickAdd(wiadomosci)
        #expect(first.status == .done)
        #expect(first.showsDeniedAlert)
        #expect(first.announcement == nil)
        #expect(!first.schedulingFailed)
        #expect(env.texts.isEmpty)
        #expect(env.service.settings.deniedAlertShown)
        #expect(await env.scheduler.pendingSorted.count == 1)
        let second = await env.service.quickAdd(tvCandidate(reminderItem("20:05", "Pogoda")))
        #expect(!second.showsDeniedAlert)
        #expect(second.announcement == "Ustawiono przypomnienie: Pogoda. Powiadomienia są wyłączone w Ustawieniach.")
        // Okno już pokazane — zapisane w pliku.
        let reloaded = env.store.load(zone: reminderZone)
        #expect(reloaded.file.settings.deniedAlertShown)
    }

    @Test func schedulingFailureIsAnnounced() async {
        let env = ReminderEnvironment()
        await env.service.start()
        await env.scheduler.failNextAdds(1)
        let result = await env.service.quickAdd(wiadomosci)
        #expect(result.status == .done)
        #expect(result.schedulingFailed)
        #expect(env.texts.last == "Nie udało się zaplanować powiadomienia.")
        // Następne uzgodnienie naprawia brak.
        #expect(await env.service.syncNotifications())
        #expect(await env.scheduler.pendingSorted.count == 1)
    }

    /// Program bez godziny, trwający, miniony, za chwilę i z archiwum — bez opcji i bez zapisu.
    @Test func unavailablePrograms() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "19:29").addingTimeInterval(30))
        await env.service.start()
        #expect(env.service.options(for: tvCandidate(reminderItem(nil))).options.isEmpty)
        #expect(env.service.options(for: tvCandidate(reminderItem(nil))).unavailability == .noStartTime)
        #expect(env.service.options(for: wiadomosci).unavailability == .startingSoon)
        #expect(env.service.options(for: tvCandidate(reminderItem("19:00", end: "19:45"))).unavailability == .onAir)
        #expect(env.service.options(for: tvCandidate(reminderItem("18:00", end: "19:00"))).unavailability == .ended)
        #expect(env.service.options(for: tvCandidate(reminderItem("17:00"))).unavailability == .ended)
        let archive = ReminderCandidates.forList([reminderItem("20:00")], source: .archive(station: tvp1, day: day("2026-12-10")), zone: reminderZone)[0]
        #expect(env.service.options(for: archive).unavailability == .archive)
        #expect(env.service.detailsState(for: archive) == nil)
        let searchArchive = ReminderCandidates.forSearchResult(reminderItem("20:00", kind: .archive, kindLabel: "Archiwum"), zone: reminderZone)
        #expect(env.service.options(for: searchArchive).unavailability == .archive)
        #expect(await env.service.quickAdd(wiadomosci).status == .unavailable)
        #expect(env.service.reminders.isEmpty)
        #expect(env.service.detailsState(for: wiadomosci)?.text == "Przypomnienie niedostępne: program rozpocznie się za chwilę.")
    }

    /// Opcje bez przypomnienia: szybka z nazwą z bieżącego czasu domyślnego i arkusz.
    @Test func optionsFollowDefaultTime() async {
        let env = ReminderEnvironment()
        await env.service.start()
        var options = env.service.options(for: wiadomosci)
        #expect(options.options.map(\.name) == ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        #expect(options.options.map(\.kind) == [.quickAdd, .chooseTime])
        #expect(options.options.map(\.opensSheet) == [false, true])
        #expect(options.stateText == nil)
        await env.service.updateSettings(ReminderSettings(leadMinutes: 90))
        options = env.service.options(for: wiadomosci)
        #expect(options.options.first?.name == "Przypomnij półtorej godziny przed")
        #expect(env.service.detailsState(for: wiadomosci)?.text == "Bez przypomnienia.")
        #expect(env.service.detailsState(for: wiadomosci)?.heading == "Przypomnienie")
    }

    // MARK: zmiana i usuwanie

    @Test func changeAndRemove() async {
        let env = ReminderEnvironment()
        await env.service.start()
        let id = try! #require(await env.service.quickAdd(wiadomosci).reminderID)
        let changed = await env.service.change(id, timing: ReminderTiming(leadMinutes: 30))
        #expect(changed.announcement == "Edytowano przypomnienie: Wiadomości, 30 minut przed.")
        #expect(await env.scheduler.pendingSorted.map(\.fireDate) == [warsaw("2026-12-10", "19:00")])
        #expect(env.service.detailsState(for: wiadomosci)?.text == "30 minut przed emisją, o 19:00.")
        #expect(env.service.detailsState(for: wiadomosci)?.options.map(\.kind) == [.remove, .change])

        await env.scheduler.deliver(upTo: warsaw("2026-12-10", "19:00"))
        let removed = await env.service.remove(id)
        #expect(removed.announcement == "Usunięto przypomnienie: Wiadomości.")
        #expect(env.service.reminders.isEmpty)
        #expect(await env.scheduler.pendingSorted.isEmpty)
        // Dostarczone też usunięte (sekcja 6.10).
        #expect(await env.scheduler.deliveredByID.isEmpty)
        #expect(await env.service.remove(id).status == .notFound)
        #expect(await env.service.change(id, timing: ReminderTiming(leadMinutes: 5)).status == .notFound)
    }

    @Test func removeAll() async {
        let env = ReminderEnvironment()
        await env.service.start()
        for (start, title) in [("19:30", "Wiadomości"), ("20:05", "Pogoda"), ("21:00", "Film")] {
            _ = await env.service.quickAdd(tvCandidate(reminderItem(start, title)))
        }
        let result = await env.service.removeAll()
        #expect(result.announcement == "Usunięto przypomnienia: 3.")
        #expect(env.service.reminders.isEmpty)
        #expect(await env.scheduler.pendingSorted.isEmpty)
        #expect(env.store.load(zone: reminderZone).file.reminders.isEmpty)
    }

    /// Zmiana ustawień domyślnych przelicza tylko przypomnienia z czasem domyślnym (sekcja 5.4), bez ogłoszeń.
    @Test func settingsChangeAffectsOnlyDefaultTiming() async {
        let env = ReminderEnvironment()
        await env.service.start()
        let defaultID = try! #require(await env.service.quickAdd(wiadomosci).reminderID)
        let customID = try! #require(await env.service.add(tvCandidate(reminderItem("21:00", "Film")), timing: ReminderTiming(leadMinutes: 15)).reminderID)
        env.base.announcer.removeAll()
        await env.service.updateSettings(ReminderSettings(leadMinutes: 30, repeats: true, intervalMinutes: 10))
        #expect(env.texts.isEmpty)
        let pending = await env.scheduler.pendingSorted
        let defaults = pending.filter { $0.identifier.contains(defaultID.uuidString.lowercased()) }.map(\.fireDate)
        let customs = pending.filter { $0.identifier.contains(customID.uuidString.lowercased()) }.map(\.fireDate)
        #expect(defaults == [warsaw("2026-12-10", "19:00"), warsaw("2026-12-10", "19:10"), warsaw("2026-12-10", "19:20"), warsaw("2026-12-10", "19:30")])
        #expect(customs == [warsaw("2026-12-10", "20:45")])
        #expect(env.store.load(zone: reminderZone).file.settings.leadMinutes == 30)
    }

    // MARK: plik i cykl życia

    @Test func persistsAcrossRestartAndCleansUp() async {
        let directory = reminderTemporaryDirectory()
        let first = ReminderEnvironment(directory: directory)
        await first.service.start()
        _ = await first.service.quickAdd(wiadomosci)
        _ = await first.service.quickAdd(tvCandidate(reminderItem("22:00", "Film")))

        let second = ReminderEnvironment(now: warsaw("2026-12-11", "02:00"), directory: directory)
        await second.service.start()
        // 19:30 + 6 godzin minęło o 01:30 — znika; 22:00 zostaje do 04:00.
        #expect(second.service.reminders.map(\.title) == ["Film"])
        #expect(second.store.load(zone: reminderZone).file.reminders.map(\.title) == ["Film"])
    }

    /// Plik z nowszej wersji: odczyt bez zapisu — czynności kończą się błędem zapisu.
    @Test func readOnlyFile() async throws {
        let directory = reminderTemporaryDirectory()
        try ReminderStore(directory: directory).save(ReminderFile(version: 9, reminders: [makeReminder(tvCandidate(reminderItem("21:00", "Film")))]))
        let env = ReminderEnvironment(directory: directory)
        await env.service.start()
        #expect(env.service.isReadOnly)
        #expect(env.service.reminders.count == 1)
        let result = await env.service.quickAdd(wiadomosci)
        #expect(result.status == .saveFailed)
        #expect(env.texts.last == "Nie udało się zapisać przypomnienia.")
        #expect(env.service.reminders.count == 1)
        // Plik nietknięty.
        #expect(env.store.load(zone: reminderZone).file.version == 9)
    }

    @Test func corruptedFileProblemIsShown() async throws {
        let directory = reminderTemporaryDirectory()
        try Data("[]".utf8).write(to: ReminderStore(directory: directory).fileURL)
        let env = ReminderEnvironment(directory: directory)
        await env.service.start()
        #expect(env.service.loadProblem == "Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.")
        #expect(RemindersListModel(service: env.service).problemText == env.service.loadProblem)
    }

    /// Start uzgadnia system: usuwa obce nasze powiadomienia, dodaje brakujące.
    @Test func startReconcilesPending() async throws {
        let directory = reminderTemporaryDirectory()
        let reminder = makeReminder(wiadomosci)
        try ReminderStore(directory: directory).save(ReminderFile(reminders: [reminder]))
        let env = ReminderEnvironment(directory: directory)
        try await env.scheduler.add(PlannedNotification(identifier: "przyp.00000000-0000-0000-0000-000000000009.1", fireDate: warsaw("2026-12-10", "20:00"), title: "", body: "", threadIdentifier: "", categoryIdentifier: ""))
        await env.service.start()
        #expect(await env.pendingIDs() == [NotificationIdentifiers.reminder(reminder.id, number: 1)])
        #expect(env.service.lastPlan?.notifications.count == 1)
    }

    // MARK: powiadomienia

    @Test func notificationRoutes() async {
        let env = ReminderEnvironment()
        await env.service.start()
        let id = try! #require(await env.service.add(wiadomosci, timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5)).reminderID)
        let opened = await env.service.handleNotification(identifier: NotificationIdentifiers.reminder(id, number: 1), action: .open)
        #expect(opened == .details(reminderID: id, source: .schedule(kind: .tv, item: reminderItem("19:30"))))
        #expect(await env.service.handleNotification(identifier: NotificationIdentifiers.guardian, action: .open) == .remindersList(announcement: nil))
        #expect(await env.service.handleNotification(identifier: "obce", action: .open) == .none)

        // „Nie przypominaj więcej”: usuwa przypomnienie i serię, bez ogłoszenia.
        env.base.announcer.removeAll()
        #expect(await env.service.handleNotification(identifier: NotificationIdentifiers.reminder(id, number: 1), action: .stop) == .none)
        #expect(env.service.reminders.isEmpty)
        #expect(await env.scheduler.pendingSorted.isEmpty)
        #expect(env.texts.isEmpty)
        // Stuknięcie powiadomienia usuniętego przypomnienia.
        #expect(await env.service.handleNotification(identifier: NotificationIdentifiers.reminder(id, number: 2), action: .open)
            == .remindersList(announcement: "To przypomnienie zostało już usunięte."))
    }

    /// Ponad 60 powiadomień: strażnik, a po upływie czasu kolejne wchodzą w budżet.
    @Test func guardianWhenOverBudget() async {
        let env = ReminderEnvironment()
        await env.service.start()
        for minute in 0..<70 {
            let date = warsaw("2026-12-10", "19:00").addingTimeInterval(TimeInterval(minute * 60))
            let local = reminderZone.local(date)
            _ = await env.service.quickAdd(tvCandidate(reminderItem(local.time.text, "Program \(minute)")))
        }
        #expect(env.service.lastPlan?.hasGuardian == true)
        #expect(await env.scheduler.pendingSorted.count == 61)
        #expect(await env.pendingIDs().last == NotificationIdentifiers.guardian)
        // O 19:30 część programów już trwa, a reszta mieści się w budżecie — strażnik znika.
        // (Programy 19:31–19:45 mają już tylko powiadomienie w chwili rozpoczęcia.)
        env.clock.now = warsaw("2026-12-10", "19:30")
        await env.scheduler.deliver(upTo: warsaw("2026-12-10", "19:30"))
        await env.service.syncNotifications()
        #expect(env.service.lastPlan?.hasGuardian == false)
        #expect(!(await env.pendingIDs()).contains(NotificationIdentifiers.guardian))
    }

    // MARK: uzgadnianie z ramówką

    /// Wczytana lista programów nanosi zmianę godziny bez zapytań, z ogłoszeniem i nowym planem.
    @Test func ingestDetectsTimeChange() async {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        env.base.announcer.removeAll()
        env.service.ingest(
            [reminderItem("19:00", "Teleexpress"), reminderItem("19:35")],
            from: .schedule(kind: .tv, station: tvp1, day: day("2026-12-10")), showsLiveOnly: false
        )
        #expect(env.service.reminders[0].start == time("19:35"))
        #expect(env.service.reminders[0].check?.annotation == "godzina zmieniona z 19:30")
        #expect(env.texts == ["Zmieniono godzinę przypomnienia: Wiadomości, teraz 19:35."])
        #expect(await waitUntilAsync { await env.scheduler.pendingSorted.first?.fireDate == warsaw("2026-12-10", "19:20") })
        // Wycinek na żywo i wyniki wyszukiwania nie są pełną ramówką — bez zmian.
        env.service.ingest([], from: .schedule(kind: .tv, station: tvp1, day: day("2026-12-10")), showsLiveOnly: true)
        #expect(env.service.reminders[0].check?.result == .timeChanged(from: time("19:30")))
        // Inna stacja albo dzień — bez zmian.
        env.service.ingest([], from: .schedule(kind: .tv, station: tvp1, day: day("2026-12-11")), showsLiveOnly: false)
        #expect(env.service.reminders[0].check?.result == .timeChanged(from: time("19:30")))
    }

    /// Lista Ulubionych uzgadnia przypomnienia stacji Telewizji (klucz z pola `favorite`).
    @Test func ingestFromFavorites() async {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        let station = Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"TVP-1"}"#, name: "TV: TVP 1",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-1", name: "TVP 1")
        )
        env.service.ingest([reminderItem("19:30", "Sport", station: station)], from: .schedule(kind: .favorites, station: station, day: day("2026-12-10")), showsLiveOnly: false)
        #expect(env.service.reminders[0].check?.result == .otherTitle("Sport"))
    }

    /// „Odśwież” na ekranie „Przypomnienia”: wszystkie reguły, ogłoszenia i błąd zapytania.
    @Test func checkSchedulesAppliesRules() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        let polsat = Station(providerId: "teleman", sourceId: "Polsat", name: "Polsat")
        let tvp2 = Station(providerId: "teleman", sourceId: "TVP-2", name: "TVP 2")
        _ = await env.service.quickAdd(wiadomosci)
        _ = await env.service.quickAdd(tvCandidate(reminderItem("19:50", "Wydarzenia", station: polsat), station: polsat))
        _ = await env.service.quickAdd(tvCandidate(reminderItem("20:05", "Film", station: tvp2), station: tvp2))
        env.base.announcer.removeAll()
        // Kolejność zapytań: według przypomnień (TVP 1, Polsat, TVP 2) — atrapa odpowiada z kolejki.
        await env.mock.enqueue(.getSchedule, try env.scheduleResponse([reminderItem("19:30")]))
        await env.mock.enqueue(.getSchedule, try env.scheduleResponse([reminderItem("19:50", "Sport", station: polsat)], station: polsat))
        await env.mock.enqueue(.getSchedule, .error(BridgeError(code: .network, message: "Brak sieci.")))
        let checked = await env.service.checkSchedules()
        #expect(checked == 2)
        #expect(env.texts == ["Sprawdzono przypomnienia: 2."])
        let byTitle = Dictionary(uniqueKeysWithValues: env.service.reminders.map { ($0.title, $0) })
        #expect(byTitle["Wiadomości"]?.check?.result == .matches)
        #expect(byTitle["Wydarzenia"]?.check?.result == .otherTitle("Sport"))
        // Błąd zapytania: bez zmian i bez adnotacji.
        #expect(byTitle["Film"]?.check == nil)
        #expect(await env.mock.callCount(of: .getSchedule) == 3)
    }

    /// Wszystkie zapytania nie powiodły się — ogłoszenie błędu mostu.
    @Test func checkSchedulesAllFailed() async {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        env.base.announcer.removeAll()
        await env.mock.setDefault(.getSchedule, .error(BridgeError(code: .network, message: "Brak sieci.")))
        #expect(await env.service.checkSchedules() == 0)
        #expect(env.texts == ["Błąd: Brak sieci."])
        #expect(env.service.reminders[0].check == nil)
    }

    /// Automatyczne sprawdzenie: najwyżej raz na godzinę, bez ogłoszeń poza zmianą godziny.
    @Test func automaticCheckIsThrottled() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        _ = await env.service.quickAdd(wiadomosci)
        env.base.announcer.removeAll()
        await env.mock.setDefault(.getSchedule, try env.scheduleResponse([reminderItem("19:40")]))
        await env.service.appDidBecomeActive()
        #expect(env.texts == ["Zmieniono godzinę przypomnienia: Wiadomości, teraz 19:40."])
        let calls = await env.mock.callCount(of: .getSchedule)
        env.clock.now = warsaw("2026-12-10", "08:30")
        await env.service.appDidBecomeActive()
        #expect(await env.mock.callCount(of: .getSchedule) == calls)
        // Po godzinie — sprawdzone niedawno (6 godzin), więc też bez zapytań.
        env.clock.now = warsaw("2026-12-10", "09:30")
        await env.service.appDidBecomeActive()
        #expect(await env.mock.callCount(of: .getSchedule) == calls)
    }

    /// Na przykładowych odpowiedziach mostu (`get_schedule--tv.json`, TVP 1, 2026-12-08): lista
    /// z ekranu i „Odśwież” potwierdzają przypomnienie; ramówka bez programu daje adnotację.
    @Test func reconcileWithFixtures() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-08", "08:00"))
        await env.service.start()
        let schedule = try fixtureResult("get_schedule--tv.json", as: ScheduleResult.self)
        let listSource = ProgramListModel.Source.schedule(kind: .tv, station: schedule.source, day: schedule.day)
        let candidates = ReminderCandidates.forList(schedule.items, source: listSource, zone: reminderZone)
        let index = try #require(schedule.items.firstIndex { $0.start == time("19:30") })
        #expect(candidates[index].title == "Wiadomości")
        _ = await env.service.quickAdd(candidates[index])
        env.service.ingest(schedule.items, from: listSource, showsLiveOnly: false)
        #expect(env.service.reminders[0].check?.result == .matches)
        // „Odśwież”: atrapa wybiera przykład `get_schedule--tv.json` dla TVP 1.
        #expect(await env.service.checkSchedules() == 1)
        #expect(env.service.reminders[0].check?.result == .matches)
        #expect(env.texts.last == "Sprawdzono przypomnienia: 1.")
        // Przykład radia nie ma tego programu.
        let radio = try fixtureResult("get_schedule--radio.json", as: ScheduleResult.self)
        #expect(ReminderReconciler.reconcile(env.service.reminders[0], lists: [radio.items], zone: reminderZone) == .missing)
    }

    /// Wynik wyszukiwania: dzień emisji z ramówki stacji; bez odpowiedzi — „nie sprawdzono w ramówce”.
    @Test func searchResultVerification() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-09", "20:00"))
        await env.service.start()
        let night = reminderItem("00:10", "Film nocny", day: "2026-12-09", kind: .tv, kindLabel: "Telewizja")
        let candidate = ReminderCandidates.forSearchResult(night, zone: reminderZone)
        #expect(!candidate.isVerified)
        // Ramówka stacji: 00:10 jest po 23:05 — następnej nocy.
        await env.mock.enqueue(.getSchedule, try env.scheduleResponse([reminderItem("23:05", "Film", day: "2026-12-09"), reminderItem("00:10", "Film nocny", day: "2026-12-09")], day: "2026-12-09"))
        let result = await env.service.quickAdd(candidate)
        #expect(result.status == .done)
        let reminder = try #require(env.service.reminders.first)
        #expect(reminder.startDate == warsaw("2026-12-10", "00:10"))
        #expect(reminder.check == nil)
        #expect(reminder.source == .search)

        // Bez odpowiedzi: dzień z pozycji i adnotacja.
        await env.mock.enqueue(.getSchedule, .error(BridgeError(code: .network, message: "Brak sieci.")))
        let other = ReminderCandidates.forSearchResult(reminderItem("21:00", "Mecz", day: "2026-12-09", kind: .tv, kindLabel: "Telewizja"), zone: reminderZone)
        _ = await env.service.quickAdd(other)
        let unverified = try #require(env.service.reminders.first { $0.title == "Mecz" })
        #expect(unverified.startDate == warsaw("2026-12-09", "21:00"))
        #expect(unverified.check?.annotation == "nie sprawdzono w ramówce")
    }
}

/// Czeka (oddając wątek), aż asynchroniczny warunek będzie spełniony.
@MainActor
func waitUntilAsync(_ condition: @MainActor () async -> Bool) async -> Bool {
    for _ in 0..<500 {
        if await condition() { return true }
        await Task.yield()
    }
    for _ in 0..<200 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}

@MainActor
@Suite("Przypomnienia: modele ekranów (sekcje 4.3, 5 i 8)")
struct ReminderScreenModelTests {
    @Test func sheetForNewReminder() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let sheet = ReminderSheetModel(candidate: tvCandidate(reminderItem("19:30")), service: env.service)
        #expect(sheet.title == "Przypomnienie")
        #expect(sheet.headerLabel == "Wiadomości, TVP 1, dziś 19:30")
        #expect(sheet.draftLeadIndex == 3)
        #expect(sheet.leadValueText == "15 minut przed emisją")
        #expect(sheet.confirmTitle == "Ustaw przypomnienie")
        #expect(!sheet.showsRemove)
        #expect(sheet.summaryText == "Przypomnienie o 19:15.")
        sheet.repeats = true
        #expect(sheet.showsIntervalPicker)
        #expect(sheet.summaryText == "Przypomnienia o 19:15, 19:20, 19:25 i 19:30.")
        sheet.leadPosition = 4
        #expect(sheet.leadValueText == "30 minut przed emisją")
        sheet.leadPosition = 0
        #expect(!sheet.canRepeat)
        #expect(sheet.repeatDisabledHint == "Odstępy działają, gdy przypomnienie jest przed emisją.")
        #expect(sheet.summaryText == "Przypomnienie o 19:30.")
        sheet.leadPosition = 12
        sheet.repeats = false
        #expect(sheet.summaryText == "Program rozpocznie się za półtorej godziny. Pierwsze przypomnienie o 19:30.")
        sheet.leadPosition = 3
        let result = await sheet.confirm()
        #expect(result.status == .done)
        #expect(env.service.reminders[0].customTiming == ReminderTiming(leadMinutes: 15))
    }

    @Test func sheetForChange() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let id = try #require(await env.service.add(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 30, intervalMinutes: 10)).reminderID)
        let sheet = try #require(ReminderSheetModel(reminderID: id, service: env.service))
        #expect(sheet.confirmTitle == "Zapisz")
        #expect(sheet.showsRemove)
        #expect(sheet.draftLeadMinutes == 30)
        #expect(sheet.repeats)
        #expect(sheet.intervalMinutes == 10)
        #expect(sheet.intervalValueText == "10 minut")
        sheet.intervalMinutes = 5
        #expect(await sheet.confirm().announcement == "Edytowano przypomnienie: Wiadomości, 30 minut przed, potem co 5 minut.")
        #expect(await sheet.remove().announcement == "Usunięto przypomnienie: Wiadomości.")
        #expect(ReminderSheetModel(reminderID: id, service: env.service) == nil)
    }

    @Test func remindersListSectionsAndRows() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let list = RemindersListModel(service: env.service)
        #expect(list.isEmpty)
        #expect(list.emptyText == "Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach.")
        _ = await env.service.add(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        _ = await env.service.quickAdd(tvCandidate(reminderItem("09:00", "Kawa", day: "2026-12-11")))
        let sections = list.sections
        #expect(sections.map(\.header) == ["Dziś, czwartek, 10 grudnia", "Jutro, piątek, 11 grudnia"])
        #expect(sections[0].rows[0].accessibilityLabel == "19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut")
        #expect(sections[1].rows[0].accessibilityLabel == "09:00, Kawa, TVP 1, 15 minut przed")
        #expect(sections[0].rows[0].options.map(\.name) == ["Usuń przypomnienie", "Edytuj przypomnienie…"])
        #expect(list.settingsRowTitle == "Ustawienia powiadomień")
        #expect(list.settingsRowValue == "15 minut przed emisją")
        #expect(list.removeAllQuestion == "Usunąć wszystkie przypomnienia (2)?")
        #expect(list.removeAllTitle == "Usuń wszystkie przypomnienia")
        let ids = list.rowIDs
        #expect(list.focusAfterRemoving(ids[0], from: ids) == ids[1])
        #expect(list.focusAfterRemoving(ids[1], from: ids) == ids[0])
        #expect(list.focusAfterRemoving(ids[0], from: [ids[0]]) == nil)
    }

    @Test func notificationSettingsModel() async {
        let env = ReminderEnvironment(authorization: .notDetermined, answer: .authorized)
        await env.service.start()
        let settings = NotificationSettingsModel(service: env.service)
        #expect(settings.statusText == "Powiadomienia: brak zgody")
        #expect(settings.statusAction == .requestAuthorization)
        #expect(settings.statusActionTitle == "Zezwól na powiadomienia")
        #expect(settings.leadValueText == "15 minut przed emisją")
        #expect(settings.summaryText == "Jedno przypomnienie 15 minut przed emisją.")
        await settings.requestAuthorization()
        #expect(settings.statusText == "Powiadomienia: włączone")
        #expect(settings.statusAction == nil)
        settings.leadPosition = 12
        #expect(settings.leadValueText == "dzień przed emisją")
        await settings.commitLead()
        await settings.setRepeats(true)
        #expect(settings.summaryText == "Pierwsze przypomnienie dzień przed emisją, potem co 5 minut w ostatnich 40 minutach, razem 10. Ostatnie w chwili rozpoczęcia.")
        await settings.setInterval(60)
        #expect(settings.intervalValueText == "godzinę")
        #expect(env.service.settings == ReminderSettings(leadMinutes: 1440, repeats: true, intervalMinutes: 60))
        await env.scheduler.setAuthorization(.denied)
        await settings.refresh()
        #expect(settings.statusText == "Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.")
        #expect(settings.statusActionTitle == "Otwórz Ustawienia")
        #expect(RemindersListModel(service: env.service).settingsRowValue == "powiadomienia wyłączone")
        settings.leadPosition = 0
        #expect(!settings.canRepeat)
        #expect(settings.repeatDisabledHint == "Odstępy działają, gdy przypomnienie jest przed emisją.")
    }

    /// Widoki wiążą suwak przez `$model.leadPosition` (`Bindable`), więc wspólna pozycja suwaka
    /// musi być zapisywalna przez ścieżkę klucza w obu modelach.
    @Test func leadPositionIsWritableThroughKeyPath() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        let sheetPosition: ReferenceWritableKeyPath<ReminderSheetModel, Double> = \.leadPosition
        let settingsPosition: ReferenceWritableKeyPath<NotificationSettingsModel, Double> = \.leadPosition
        let sheet = ReminderSheetModel(candidate: tvCandidate(reminderItem("19:30")), service: env.service)
        sheet[keyPath: sheetPosition] = 40
        #expect(sheet.draftLeadIndex == ReminderScale.maximumLeadIndex)
        let settings = NotificationSettingsModel(service: env.service)
        settings[keyPath: settingsPosition] = -3
        #expect(settings.draftLeadIndex == 0)
    }
}
