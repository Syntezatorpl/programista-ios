import Foundation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Wyszukiwanie")
struct SearchModelTests {
    @Test func onlineSearchGroupsByStationAndDay() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search.json"))
        let model = SearchModel(context: env.context)
        #expect(model.statusText == "Wpisz frazę i naciśnij Szukaj.")
        #expect(model.resultsLabel == "Wyniki: 0")
        model.query = "wiadomości"
        await model.search()
        #expect(model.resultsLabel == "Wyniki: 100")
        #expect(model.canLoadMore)
        #expect(model.statusText == "Wyniki (online): 100 • następna strona")
        #expect(env.texts == ["Znaleziono 100 wyników online. Dostępna jest następna strona."])
        // Krok 20: z liczbą wyników stacji i dnia.
        #expect(model.sourceRows.map(\.accessibilityLabel) == [
            "Polskie Radio Jedynka, 1 wynik", "TVP 1 (Archiwum), 1 wynik", "TVP 1 (Telewizja), 1 wynik",
            "TVP 1 (TV z udogodnieniami), 1 wynik", "TVP Info, 96 wyników",
        ])
        #expect(model.sourceRows.map(\.countText) == ["1 wynik", "1 wynik", "1 wynik", "1 wynik", "96 wyników"])
        #expect(model.dayRows.map(\.accessibilityLabel) == [
            "środa, 1 marca 1995, 1 wynik", "Dziś, wtorek, 8 grudnia, 50 wyników", "Jutro, środa, 9 grudnia, 49 wyników",
        ])
        let info = try #require(model.results?.sources.last)
        #expect(model.dayRows(for: info).map(\.accessibilityLabel) == ["Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia"])
        #expect(model.sourceRows(for: fixtureToday).map(\.accessibilityLabel) == [
            "TVP 1 (Telewizja), 1 wynik", "TVP 1 (TV z udogodnieniami), 1 wynik", "TVP Info, 48 wyników",
        ])
        let call = try #require(await env.mock.calls(of: .search).first)
        #expect(call.arguments == .object([
            "query": .string("wiadomości"),
            "kinds": .array([.string("tv"), .string("radio"), .string("tv_accessibility"), .string("archive")]),
        ]))
        let list = try #require(model.makeProgramList(source: info, day: fixtureToday))
        #expect(list.source == .search(searchId: "search-1", source: info, day: fixtureToday))
        #expect(SearchModel.Grouping.allCases.map(\.title) == ["wg kanałów", "wg dni"])
    }

    @Test func showMoreAppendsAndDisablesButton() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search.json"))
        let model = SearchModel(context: env.context)
        model.query = "wiadomości"
        await model.search()
        model.selectedSourceID = model.results?.sources[4].id
        await model.loadMore()
        #expect(model.resultsLabel == "Wyniki: 104")
        #expect(!model.canLoadMore)
        #expect(model.statusText == "Wyniki (online): 104")
        #expect(model.selectedSourceID == model.results?.sources[4].id)
        #expect(env.texts.last == "Dodano 4 wyniki. Razem: 104. Bez nowych stacji, wyniki doszły do stacji z listy.", "krok 20: wyniki doszły do TVP Info, lista stacji bez zmian")
        #expect(model.sourceRows.last?.accessibilityLabel == "TVP Info, 100 wyników", "liczba przy stacji rośnie")
        #expect(await env.mock.calls(of: .searchMore).first?.arguments == .object(["search_id": .string("search-1")]))
        await model.loadMore()
        #expect(await env.mock.callCount(of: .searchMore) == 1)
    }

    @Test func localFallbackAnnouncesWarning() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search--local.json"))
        let model = SearchModel(context: env.context)
        model.query = "wiadomości"
        await model.search()
        #expect(!model.canLoadMore)
        #expect(model.statusText == "Wyniki (lokalnie): 2 • Nie udało się połączyć z serwerem wyszukiwania.")
        #expect(env.texts == ["Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania."])
    }

    @Test func emptyQueryAndErrors() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search--empty-query.json"))
        let model = SearchModel(context: env.context)
        model.query = " "
        await model.search()
        #expect(model.state == .empty(message: "Wpisz frazę i naciśnij Szukaj."))
        #expect(env.texts == ["Wpisz frazę i naciśnij Szukaj."])

        await env.mock.enqueue(.search, .fixture("error--storage.json"))
        model.query = "wiadomości"
        await model.search()
        #expect(model.statusText == "Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji.")
        #expect(env.texts.last == "Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji.")
    }

    @Test func showMoreErrorKeepsResults() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search.json"))
        await env.mock.enqueue(.searchMore, .fixture("error--search_not_found.json"))
        let model = SearchModel(context: env.context)
        model.query = "wiadomości"
        await model.search()
        await model.loadMore()
        #expect(model.resultsLabel == "Wyniki: 100")
        #expect(model.moreError?.recovery == .searchAgain)
        #expect(env.texts.last == "Błąd wyszukiwania: Wyniki tego wyszukiwania wygasły. Wyszukaj ponownie.")
        #expect(model.canLoadMore)
    }

    @Test func kindFiltersAreSavedAndUsed() async throws {
        let env = TestEnvironment()
        let model = SearchModel(context: env.context)
        await model.loadSettings()
        #expect(ContentKind.all.map(model.isKindEnabled) == [true, true, true, true])
        await model.setKind(.archive, enabled: false)
        let save = try #require(await env.mock.calls(of: .setSettings).first)
        #expect(save.arguments == .object(["search_kind_filters": .object([
            "tv": .bool(true), "radio": .bool(true), "tv_accessibility": .bool(true), "archive": .bool(false),
        ])]))
        model.query = "wiadomości"
        await model.search()
        let search = try #require(await env.mock.calls(of: .search).first)
        #expect(search.arguments["kinds"] == .array([.string("tv"), .string("radio"), .string("tv_accessibility")]))

        await env.mock.enqueue(.setSettings, .fixture("error--io.json"))
        await model.setKind(.radio, enabled: false)
        #expect(!model.isKindEnabled(.radio))
        #expect(env.texts.last == "Nie udało się zapisać filtrów wyszukiwania.")
    }

    @Test func newerSearchWinsOverOlder() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.search, .fixture("search--local.json"))
        await env.mock.enqueue(.search, .fixture("search.json"))
        let gate = await env.mock.holdNext(.search)
        let model = SearchModel(context: env.context)
        model.query = "stare"
        let older = Task { await model.search() }
        await gate.waitForArrival()
        model.query = "wiadomości"
        await model.search()
        await gate.open()
        await older.value
        #expect(model.results?.mode == .online)
        #expect(model.resultsLabel == "Wyniki: 100")
        #expect(env.texts == ["Znaleziono 100 wyników online. Dostępna jest następna strona."])
    }
}

@MainActor
@Suite("Programy archiwalne")
struct ArchiveModelTests {
    @Test func yearsMonthsDaysStations() async throws {
        let env = TestEnvironment()
        let model = ArchiveModel(context: env.context)
        await model.loadYears()
        #expect(model.yearRows.map(\.accessibilityLabel) == ["1996", "1995"])
        #expect(env.texts == ["Wczytano 2 lata."])
        let months = model.monthRows(in: 1995)
        #expect(months.count == 12)
        #expect(months[2].accessibilityLabel == "Marzec")
        #expect(months[2].title == "Marzec 1995")
        #expect(months[11].accessibilityLabel == "Grudzień")

        let march = ArchiveModel.MonthKey(year: 1995, month: 3)
        await model.loadDays(in: march)
        #expect(model.dayRows(in: march).map(\.accessibilityLabel) == ["środa, 1 marca 1995", "czwartek, 2 marca 1995"])
        #expect(env.texts.last == "Wczytano 2 dni.")
        await model.loadDays(in: march)
        #expect(await env.mock.callCount(of: .archiveDaysInMonth) == 1)
        await model.loadDays(in: march, forceRefresh: true)
        #expect(await env.mock.callCount(of: .archiveDaysInMonth) == 2)

        await model.loadStations(on: day("1995-03-01"))
        #expect(model.stationRows(on: day("1995-03-01")).map(\.accessibilityLabel) == ["TVP 1", "TVP 2"])
        #expect(model.dayTitle(day("1995-03-01")) == "środa, 1 marca 1995")
        #expect(env.texts.last == "Wczytano 2 stacje.")

        let list = model.makeProgramList(station: Stations.archiveTvp1, day: day("1995-03-01"))
        #expect(list.source == .archive(station: Stations.archiveTvp1, day: day("1995-03-01")))
    }

    @Test func emptyMonthAndErrorThenRetry() async throws {
        let env = TestEnvironment()
        let model = ArchiveModel(context: env.context)
        let april = ArchiveModel.MonthKey(year: 1995, month: 4)
        await env.mock.enqueue(.archiveDaysInMonth, try .result(ArchiveMonthDays(year: 1995, month: 4, monthName: "Kwiecień", days: [])))
        await model.loadDays(in: april)
        #expect(model.days(in: april) == .empty(message: "Brak danych."))
        #expect(env.texts == ["Brak danych."])

        let secondOfMarch = day("1995-03-02")
        await env.mock.enqueue(.archiveSourcesForDay, .error(BridgeError(code: .network, message: "Błąd sieci: timeout")))
        await model.loadStations(on: secondOfMarch)
        #expect(model.stations(on: secondOfMarch).phase == .failed)
        #expect(env.texts.last == "Błąd: Błąd sieci: timeout")
        await model.loadStations(on: secondOfMarch)
        #expect(model.stations(on: secondOfMarch).phase == .loaded)
    }

    @Test func slowLevelsAnnounceWhatIsLoading() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ArchiveModel(context: env.context)
        await model.loadYears()
        env.announcer.removeAll()
        let gate = await env.mock.holdNext(.archiveDaysInMonth)
        let task = Task { await model.loadDays(in: ArchiveModel.MonthKey(year: 1995, month: 3)) }
        await gate.waitForArrival()
        #expect(await waitUntil { env.texts == ["Ładowanie dni: marzec 1995…"] })
        await gate.open()
        await task.value

        env.announcer.removeAll()
        let stationsGate = await env.mock.holdNext(.archiveSourcesForDay)
        let stationsTask = Task { await model.loadStations(on: day("1995-03-01")) }
        await stationsGate.waitForArrival()
        #expect(await waitUntil { env.texts == ["Ładowanie stacji: środa, 1 marca 1995…"] })
        await stationsGate.open()
        await stationsTask.value
    }
}

@MainActor
@Suite("Dane i dostawcy")
struct MaintenanceModelTests {
    @Test func providersStatusRows() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        await model.loadProvidersStatus()
        #expect(model.providerRows.map(\.accessibilityLabel) == [
            "Telewizja: paczka 0.1.46, 1 dostawca",
            "Programy TV z udogodnieniami: paczka 0.1.46, 2 dostawcy",
            "Radio: paczka 0.1.46, 2 dostawcy",
            "Programy archiwalne: paczka 0.1.46, 1 dostawca",
        ])
        #expect(env.texts.isEmpty)
    }

    @Test func manualUpdateAnnouncesAndRefreshesTabs() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        await model.updateProviders()
        let message = "Zaktualizowano dostawców: tv=0.1.46, radio=0.1.46, archive=0.1.46, tv_accessibility=0.1.46."
        #expect(model.providersMessage == message)
        #expect(env.texts == [message])
        #expect(env.context.dataRevision == 1)
        #expect(!model.isUpdatingProviders)
        #expect(model.providerRows.count == 4)
        #expect(await env.mock.calls(of: .updateProviders).first?.arguments == .object(["force_check": .bool(true)]))
    }

    @Test func automaticCheckIsQuietWhenNothingChanged() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.updateProviders, .fixture("update_providers--current.json"))
        let model = MaintenanceModel(context: env.context)
        await model.updateProviders(automatic: true)
        #expect(model.providersMessage == "Dostawcy są aktualni.")
        #expect(env.texts.isEmpty)
        // Krok 11: bez nowych paczek listy i indeks udogodnień zostają (most ich nie unieważnia).
        #expect(env.context.dataRevision == 0)
    }

    @Test func updateErrors() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.updateProviders, .fixture("error--provider_pack.json"))
        await env.mock.enqueue(.updateProviders, .fixture("error--provider_pack.json"))
        let model = MaintenanceModel(context: env.context)
        let text = "Błąd aktualizacji dostawców: Pobrana paczka dostawców jest uszkodzona."
        await model.updateProviders(automatic: true)
        #expect(model.providersMessage == text)
        #expect(env.texts.isEmpty)
        await model.updateProviders()
        #expect(env.texts == [text])
        #expect(env.context.dataRevision == 0)
    }

    @Test func secondUpdateWhileRunningIsIgnored() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = MaintenanceModel(context: env.context)
        let gate = await env.mock.holdNext(.updateProviders)
        let task = Task { await model.updateProviders() }
        await gate.waitForArrival()
        #expect(model.isUpdatingProviders)
        #expect(model.providersMessage == "Aktualizowanie dostawców…")
        await model.updateProviders()
        #expect(await env.mock.callCount(of: .updateProviders) == 1)
        #expect(await waitUntil { env.texts == ["Aktualizowanie dostawców…"] })
        await gate.open()
        await task.value
        #expect(env.texts.count == 2)
    }

    @Test func clearCacheForcesNextLoads() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        await model.clearCache()
        #expect(model.cacheMessage == "Wyczyszczono cache.")
        #expect(env.texts == ["Wyczyszczono cache."])
        #expect(env.context.forceRefreshAfterClear)
        #expect(env.context.dataRevision == 1)
    }

    @Test func logFiles() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        await model.loadLogFiles()
        #expect(model.logFiles.value?.files.map(\.name) == ["programista-20261208-120000.log"])
        #expect(model.logFiles.value?.keepFiles == 5)
    }
}

@MainActor
@Suite("Formularz zgłoszenia")
struct FeedbackFormTests {
    @Test func titleIsCheckedFirst() async {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        model.descriptionText = "Opis"
        model.title = "   "
        #expect(await model.prepare() == nil)
        #expect(model.validationMessage == "Tytuł jest wymagany.")
        #expect(model.invalidField == .title)
        #expect(env.texts == ["Tytuł jest wymagany."])
        #expect(await env.mock.calls.isEmpty)
    }

    @Test func descriptionIsRequired() {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        model.title = "Brak ramówki"
        #expect(!model.validate())
        #expect(model.validationMessage == "Opis jest wymagany.")
        #expect(model.invalidField == .description)
        model.descriptionText = "Pusta lista."
        #expect(model.validate())
        #expect(model.validationMessage == nil)
    }

    @Test func preparesReportForShareSheet() async throws {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        model.title = " Brak ramówki Radia 357 "
        model.descriptionText = "Po wybraniu stacji lista programów jest pusta."
        model.email = "uzytkownik@example.com"
        #expect(try jsonValue(model.request) == fixtureArguments("feedback_prepare.json"))
        let prepared = try #require(await model.prepare())
        #expect(prepared.subject == "Programista iOS: błąd — Brak ramówki Radia 357")
        #expect(prepared.kindLabel == "Błąd")
        #expect(prepared.attachments.count == 2)
        #expect(prepared.log?.truncated == false)
        #expect(model.state.phase == .loaded)
        #expect(env.texts == ["Zgłoszenie gotowe do wysłania."])
    }

    @Test func emptyEmailAndNoLogAreOmitted() throws {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        model.kind = .suggestion
        model.title = "Tytuł"
        model.descriptionText = "Opis"
        model.email = "  "
        model.includeLog = false
        model.logFile = "programista-20261208-120000.log"
        #expect(try jsonValue(model.request) == .object([
            "kind": .string("suggestion"), "title": .string("Tytuł"), "description": .string("Opis"),
            "include_log": .bool(false),
        ]))
    }

    @Test func bridgeValidationMessageGoesToForm() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.feedbackPrepare, .fixture("error--invalid_input.json"))
        let model = FeedbackFormModel(context: env.context)
        model.title = "x"
        model.descriptionText = "y"
        #expect(await model.prepare() == nil)
        #expect(model.validationMessage == "Tytuł jest wymagany.")
        #expect(model.invalidField == .title)
        #expect(model.state.phase == .idle)
        #expect(env.texts == ["Tytuł jest wymagany."])
    }
}

@MainActor
@Suite("Reguła ogłoszeń w modelach")
struct AnnouncementTimingTests {
    @Test func startWaitsForPolicyDelay() async {
        let recorder = SleepRecorder()
        let env = TestEnvironment(sleep: { duration in
            await recorder.record(duration)
            try await Task.sleep(for: .seconds(3600))
        })
        let model = NowTvModel(context: env.context)
        let gate = await env.mock.holdNext(.nowTv)
        let task = Task { await model.load() }
        await gate.waitForArrival()
        #expect(await waitUntil { !env.texts.isEmpty } == false)
        #expect(await recorder.durations == [.seconds(1)])
        await gate.open()
        await task.value
        #expect(env.texts == ["Załadowano programy: 3. Emitowane teraz: 2."])
    }

    @Test func supersededRequestDoesNotAnnounceStart() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let sequence = RequestSequence()
        let request = sequence.begin()
        sequence.invalidate()
        let outcome = await env.context.run(sequence, request, startAnnouncement: "Start…") {
            try await Task.sleep(for: .milliseconds(50))
            return 1
        }
        if case .superseded(let cancelled) = outcome {
            #expect(!cancelled)
        } else {
            Issue.record("oczekiwano odrzucenia odpowiedzi")
        }
        #expect(env.texts.isEmpty)
    }

    @Test func loadStateKeepsPreviousValue() {
        let loaded: LoadState<[Int]> = .loaded([1, 2])
        #expect(loaded.startingLoad() == .loading(previous: [1, 2]))
        #expect(loaded.startingLoad().cancellingLoad() == .loaded([1, 2]))
        let error = BridgeError(code: .io, message: "x")
        #expect(loaded.failing(with: error) == .failed(error, previous: [1, 2]))
        #expect(loaded.failing(with: error).value == [1, 2])
        #expect(LoadState<[Int]>.idle.startingLoad().cancellingLoad() == .idle)
        #expect(LoadState<[Int]>.empty(message: "Brak.").emptyMessage == "Brak.")
    }

    /// Krok 17: ponowne wczytanie po błędzie pokazuje dalej błąd z „Spróbuj ponownie”.
    @Test func loadStateRetryKeepsErrorOnScreen() {
        let error = BridgeError(code: .network, message: "Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.")
        let failed: LoadState<[Int]> = .failed(error, previous: [1])
        let retrying = failed.startingLoad()
        #expect(retrying == .retrying(error, previous: [1]))
        #expect(retrying.isLoading)
        #expect(retrying.phase == .loading)
        #expect(retrying.error == nil)
        #expect(retrying.displayedError == error)
        #expect(retrying.value == [1])
        #expect(retrying.startingLoad() == retrying, "kolejne „Spróbuj ponownie” w trakcie")
        #expect(retrying.cancellingLoad() == failed, "anulowanie wraca do błędu")
        #expect(failed.displayedError == error)
        #expect(LoadState<[Int]>.loading(previous: nil).displayedError == nil)
        let again = BridgeError(code: .network, message: "Przekroczono czas oczekiwania na odpowiedź serwisu.")
        #expect(retrying.failing(with: again) == .failed(again, previous: [1]))
    }
}
