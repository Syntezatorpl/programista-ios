import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 9: logika ekranów zakładek „Programy TV z udogodnieniami” i Wyszukiwanie bez
/// SwiftUI — model zakładki udogodnień (`AccessibilityTabModel`), wiersz stanu i przyciski
/// wyszukiwania, identyfikatory wierszy, teksty oraz nowe warianty atrapy testów interfejsu
/// (także zachowanie przy braku sieci).
@MainActor
@Suite("Udogodnienia i wyszukiwanie w interfejsie")
struct AccessibilitySearchInterfaceTests {
    static let running22 = A11yJobStatus(
        jobId: "a11y_index-2", state: .running, phase: .pairs, done: 4, total: 18, percent: 22,
        cancelRequested: false, message: "Analizowanie udogodnień…"
    )

    static func cancelling22() -> A11yJobStatus {
        var status = running22
        status.cancelRequested = true
        return status
    }

    static func stations(_ names: [String]) -> SourceList {
        SourceList(kind: .tvAccessibility, sources: names.map {
            Station(providerId: "tvp", sourceId: $0.lowercased().replacingOccurrences(of: " ", with: ""), name: $0, isFavorite: false)
        })
    }

    // MARK: - Zakładka udogodnień

    @Test func firstEntryAnalyzesThenShowsListsOnce() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--none.json"))
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = AccessibilityTabModel(context: env.context)
        #expect(!model.hasLoaded)
        #expect(model.analysisSection == nil, "przed pierwszą odpowiedzią mostu — bez sekcji analizy")
        await model.loadIfNeeded()
        #expect(model.hasLoaded)
        #expect(model.analysis.analysis == .finished)
        #expect(model.analysisSection == nil)
        #expect(model.browser.stationRows.map(\.accessibilityLabel) == ["Polsat", "TVP 1", "TVP 2"])
        #expect(model.browser.stationRows.allSatisfy { $0.favoriteActionName == nil }, "bez ulubionych w tej zakładce")
        #expect(!model.browser.supportsStationFilter, "bez filtru stacji, jak na desktopie")
        #expect(env.texts == ["Analiza udogodnień zakończona: 3 stacje, 4 dni."])
        #expect(model.isSettled)

        // Powrót na ekran bez zmiany danych nic nie wczytuje.
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 1)
        #expect(await env.mock.callCount(of: .getSettings) == 1)
    }

    @Test func dataChangeStartsNewAnalysisWithoutForce() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = AccessibilityTabModel(context: env.context)
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 0, "gotowy indeks — bez analizy")

        env.context.dataDidChange(cacheCleared: true)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        await model.loadIfNeeded()
        let start = try #require(await env.mock.calls(of: .a11yIndexStart).first)
        #expect(start.arguments == .object(["force_refresh": .bool(false), "rebuild": .bool(false)]))
        #expect(model.analysis.analysis == .finished)

        // Ponowne pojawienie się ekranu bez kolejnej zmiany danych — bez analizy.
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 1)
    }

    @Test func refreshRebuildsIndexLikeDesktopRefreshAll() async throws {
        let env = TestEnvironment()
        let model = AccessibilityTabModel(context: env.context)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        await model.refresh(force: true)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        await model.refresh(force: false)
        let starts = await env.mock.calls(of: .a11yIndexStart)
        #expect(starts.map(\.arguments) == [
            .object(["force_refresh": .bool(true), "rebuild": .bool(true)]),
            .object(["force_refresh": .bool(false), "rebuild": .bool(true)]),
        ])
        #expect(model.hasLoaded)
        #expect(env.texts == [
            "Analiza udogodnień zakończona: 3 stacje, 4 dni.",
            "Analiza udogodnień zakończona: 3 stacje, 4 dni.",
        ])
    }

    @Test func analysisSectionFollowsProgressCancelAndRestart() async throws {
        let env = TestEnvironment()
        let model = AccessibilityTabModel(context: env.context)
        let gate = MockGate()
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, try .result(Self.running22))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--cancelled.json"), gate: gate)
        let task = Task { await model.perform(.start) }
        await gate.waitForArrival()

        let running = try #require(model.analysisSection)
        #expect(running == AnalysisSection(
            text: "Analizowanie udogodnień…", isRunning: true, progressFraction: 0.22,
            progressValue: "22 procent, krok 4 z 18", action: .cancel
        ))
        #expect(running.action.title == "Przerwij analizę")
        #expect(!model.isSettled)

        await env.mock.enqueue(.a11yIndexCancel, try .result(Self.cancelling22()))
        await model.perform(.cancel)
        #expect(model.analysisSection?.text == "Przerywanie analizy…")
        #expect(model.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        #expect(model.analysisSection?.action == .cancel, "przycisk zostaje w tym samym miejscu (fokus VoiceOver)")

        await gate.open()
        await task.value
        let cancelled = try #require(model.analysisSection)
        #expect(cancelled == AnalysisSection(
            text: "Przerwano analizowanie udogodnień.", isRunning: false, progressFraction: nil,
            progressValue: nil, action: .start
        ))
        #expect(cancelled.action.title == "Analizuj udogodnienia")
        #expect(env.texts == ["Przerwano analizowanie udogodnień."])

        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        await model.perform(.start)
        #expect(model.analysisSection == nil)
        #expect(env.texts.last == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")
    }

    @Test func failedAndVanishedAnalysisOfferAction() async throws {
        let env = TestEnvironment()
        let model = AccessibilityTabModel(context: env.context)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, try .result(A11yJobStatus(
            jobId: "a11y_index-2", state: .failed, phase: .failed, message: "Błąd sieci: timeout",
            error: BridgeErrorPayload(code: "network", message: "Błąd sieci: timeout")
        )))
        await model.perform(.start)
        let failed = try #require(model.analysisSection)
        #expect(failed.text == "Błąd: Błąd sieci: timeout")
        #expect(failed.action == .retry && failed.action.title == "Spróbuj ponownie")

        // Zadanie zniknęło (np. ponowne `init` mostu): trzeba uruchomić analizę od nowa.
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--none.json"))
        await model.perform(.retry)
        let vanished = try #require(model.analysisSection)
        #expect(vanished.text == "Udogodnienia nie zostały jeszcze przeanalizowane.")
        #expect(vanished.action == .start)
    }

    @Test func retryListsAnalyzesOnlyWithoutIndex() async throws {
        let env = TestEnvironment()
        let model = AccessibilityTabModel(context: env.context)
        await env.mock.enqueue(.listSources, .fixture("error--a11y_index_not_ready.json"))
        await model.browser.load()
        #expect(model.browser.needsAccessibilityAnalysis)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        await model.retryLists()
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 1)
        #expect(model.browser.stations.phase == .loaded)

        await env.mock.enqueue(.listSources, .error(BridgeError(code: .storage, message: "Błąd bazy danych: database is locked")))
        await model.browser.load()
        #expect(!model.browser.needsAccessibilityAnalysis)
        await model.retryLists()
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 1, "inny błąd — tylko ponowne wczytanie list")
        #expect(model.browser.stations.phase == .loaded)
    }

    @Test func filterChangeAnnouncesWhatRemains() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = AccessibilityTabModel(context: env.context)
        await model.loadIfNeeded()
        #expect(env.texts == ["Wczytano 3 stacje."])

        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: false, n: true))))
        await env.mock.enqueue(.listSources, try .result(Self.stations(["TVP 1", "TVP 2"])))
        await model.setFilter(.signLanguage, enabled: false)
        #expect(!model.analysis.isFilterEnabled(.signLanguage))
        #expect(env.texts.last == "Wczytano 2 stacje.")

        model.browser.viewMode = .byDay
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: false, n: false))))
        await env.mock.enqueue(.listDays, try .result(DayList(kind: .tvAccessibility, today: fixtureToday, days: [fixtureToday])))
        await model.setFilter(.subtitles, enabled: false)
        #expect(env.texts.last == "Wczytano 1 dzień.")

        model.browser.viewMode = .byChannel
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: false, jm: false, n: false))))
        await env.mock.enqueue(.listSources, try .result(Self.stations([])))
        await model.setFilter(.audioDescription, enabled: false)
        #expect(env.texts.last == "Brak stacji.")

        // Błąd zapisu: pole wraca, ogłoszenie tylko o błędzie.
        let count = env.texts.count
        await env.mock.enqueue(.setSettings, .fixture("error--io.json"))
        await model.setFilter(.audioDescription, enabled: true)
        #expect(!model.analysis.isFilterEnabled(.audioDescription))
        #expect(Array(env.texts.dropFirst(count)) == ["Nie udało się zapisać filtrów."])
    }

    @Test func quickFilterChangesAnnounceOnlyTheLast() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = AccessibilityTabModel(context: env.context)
        await model.loadIfNeeded()
        let gate = await env.mock.holdNext(.setSettings)
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: false, n: true))))
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: false, n: false))))
        await env.mock.enqueue(.listSources, try .result(Self.stations(["TVP 1"])))
        let first = Task { await model.setFilter(.signLanguage, enabled: false) }
        await gate.waitForArrival()
        await model.setFilter(.subtitles, enabled: false)
        await gate.open()
        await first.value
        #expect(env.texts == ["Wczytano 3 stacje.", "Wczytano 1 stację."])
        #expect(await env.mock.callCount(of: .listSources) == 2)
    }

    @Test func filterChangeDuringAnalysisIsQuiet() async throws {
        let env = TestEnvironment()
        let model = AccessibilityTabModel(context: env.context)
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: true, n: false))))
        await model.setFilter(.subtitles, enabled: false)
        #expect(env.texts.isEmpty, "bez gotowego indeksu list nie ma — nic do ogłoszenia")
        #expect(await env.mock.callCount(of: .listSources) == 0)
    }

    // MARK: - Wyszukiwanie

    @Test func searchStatusRowButtonsAndRows() async throws {
        let env = TestEnvironment()
        let model = SearchModel(context: env.context)
        #expect(model.statusRow == SearchStatusRow(text: "Wpisz frazę i naciśnij Szukaj.", accessibilityLabel: "Wpisz frazę i naciśnij Szukaj."))
        #expect(!model.showsResults && !model.showsMoreButton && !model.offersMoreRetry)
        #expect(model.visibleRowFocusIDs.isEmpty && model.preferredFocusRowID == nil)
        #expect(model.resultsHeader == "Wyniki: 0")

        let gate = await env.mock.holdNext(.search)
        await env.mock.enqueue(.search, .fixture("search.json"))
        model.query = "wiadomości"
        let task = Task { await model.search() }
        await gate.waitForArrival()
        #expect(model.statusRow == SearchStatusRow(text: "Wyszukiwanie…", accessibilityLabel: "Wyszukiwanie…", isLoading: true))
        await gate.open()
        await task.value

        #expect(model.statusRow == SearchStatusRow(
            text: "Wyniki (online): 100 • następna strona",
            accessibilityLabel: "Znaleziono 100 wyników online. Dostępna jest następna strona."
        ))
        #expect(model.resultsHeader == "Wyniki: 100")
        #expect(model.showsResults && model.showsMoreButton && !model.offersMoreRetry)
        #expect(model.visibleRowFocusIDs == [
            "wynik:radio/polskieradio/jedynka", "wynik:archive/fandom-archive/TVP 1", "wynik:tv/teleman/TVP-1",
            "wynik:tv_accessibility/tvp/tvp1", "wynik:tv/teleman/TVP-Info",
        ])
        #expect(model.preferredFocusRowID == "wynik:radio/polskieradio/jedynka")
        let info = try #require(model.results?.sources.last)
        model.selectedSourceID = info.id
        #expect(model.preferredFocusRowID == "wynik:tv/teleman/TVP-Info")
        #expect(model.daysTitle(for: info) == "TVP Info")

        let token = model.settleToken
        model.grouping = .byDay
        #expect(model.settleToken != token)
        #expect(model.visibleRowFocusIDs == ["dzien:1995-03-01", "dzien:2026-12-08", "dzien:2026-12-09"])
        #expect(model.preferredFocusRowID == "dzien:1995-03-01")
        model.selectedDay = fixtureToday
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")
        #expect(model.stationsTitle(for: fixtureToday) == "Dziś, wtorek, 8 grudnia")

        // Wiersze wyników na liście programów: typ w etykiecie i jako napis.
        let tvp1 = try #require(model.results?.sources.first { $0.providerId == "teleman" && $0.sourceId == "TVP-1" })
        let list = try #require(model.makeProgramList(source: tvp1, day: fixtureToday))
        await list.load()
        #expect(list.title == "TVP 1 (Telewizja), Dziś, wtorek, 8 grudnia")
        #expect(list.rows.map(\.accessibilityLabel) == ["19:30, Wiadomości, magazyn informacyjny, Telewizja"])
        #expect(list.rows.first?.kindText == "Telewizja")
        let details = list.makeDetails(for: try #require(list.rows.first))
        await details.load()
        #expect(details.text == "Najważniejsze wydarzenia dnia w kraju i na świecie.", "opis z serwera wyszukiwania")
    }

    @Test func searchErrorsScenarioOffersRetryForSearchAndMore() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .searchErrors)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: backend, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let model = SearchModel(context: context)
        model.query = "wiadomości"
        await model.search()
        #expect(model.statusRow == SearchStatusRow(
            text: "Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji.",
            accessibilityLabel: "Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji.",
            offersRetry: true
        ))
        #expect(!model.showsResults)
        #expect(announcer.texts == ["Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji."])

        await model.search()
        #expect(model.showsResults && model.showsMoreButton)

        await model.loadMore()
        #expect(model.statusRow.text == "Błąd wyszukiwania: Nie udało się połączyć z serwerem wyszukiwania.")
        #expect(model.statusRow.accessibilityLabel == model.statusRow.text)
        #expect(!model.statusRow.offersRetry, "„Spróbuj ponownie” dotyczy tu „Pokaż więcej”")
        #expect(model.showsResults && !model.showsMoreButton && model.offersMoreRetry)
        #expect(model.resultsHeader == "Wyniki: 100", "wyniki zostają")

        await model.loadMore()
        #expect(model.resultsHeader == "Wyniki: 104")
        #expect(!model.showsMoreButton && !model.offersMoreRetry)
        #expect(model.statusRow.accessibilityLabel == "Znaleziono 104 wyniki online.")
        #expect(announcer.texts.last == "Dodano 4 wyniki. Razem: 104. Bez nowych stacji, wyniki doszły do stacji z listy.")
    }

    /// PLAN.md, krok 9: „zachowanie przy braku sieci sprawdzone testem” — wariant atrapy,
    /// który odpowiada tak jak most bez dostępu do serwera wyszukiwania.
    @Test func offlineSearchSaysWhereResultsComeFrom() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .searchOffline)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: backend, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let model = SearchModel(context: context)
        model.query = "teleranek"
        await model.search()
        let nothing = "Brak wyników (w pobranych danych). Nie udało się połączyć z serwerem wyszukiwania."
        #expect(model.state == .empty(message: nothing))
        #expect(model.statusRow == SearchStatusRow(text: nothing, accessibilityLabel: nothing))
        #expect(!model.showsResults && !model.showsMoreButton)
        #expect(announcer.texts == [nothing])

        model.query = "wiadomości"
        await model.search()
        #expect(model.statusRow == SearchStatusRow(
            text: "Wyniki (lokalnie): 2 • Nie udało się połączyć z serwerem wyszukiwania.",
            accessibilityLabel: "Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania."
        ))
        #expect(model.showsResults && !model.showsMoreButton, "bez sieci nie ma następnej strony")
        #expect(model.sourceRows.map(\.accessibilityLabel) == ["TVP 1 (Telewizja), 1 wynik", "TVP 1 (TV z udogodnieniami), 1 wynik"])

        let source = try #require(model.results?.sources.first)
        let list = try #require(model.makeProgramList(source: source, day: fixtureToday))
        await list.load()
        let details = list.makeDetails(for: try #require(list.rows.first))
        await details.load()
        #expect(details.text == "magazyn informacyjny", "szczegóły z pobranych danych, bez serwera")

        // Sprawdzenie dostawców przy starcie też się nie udaje (bez sieci).
        let maintenance = MaintenanceModel(context: context)
        await maintenance.updateProviders(automatic: true)
        #expect(maintenance.providersMessage?.hasPrefix("Błąd aktualizacji dostawców: ") == true)
    }

    @Test func searchFocusIdentifiersKeepKindAndSpaces() {
        let archive = SearchSourceID(kind: .archive, providerId: "fandom-archive", sourceId: "TVP 1")
        #expect(SearchModel.focusID(archive) == "wynik:archive/fandom-archive/TVP 1")
        #expect(SearchModel.focusID(fixtureToday) == "dzien:2026-12-08")
    }

    // MARK: - Atrapa testów interfejsu

    @Test func uiTestScenariosForAccessibilityTab() async throws {
        // Każdy wariant: gotowy indeks, a nowa analiza kończy się przy pierwszym odpytaniu.
        let standard = UITestBackend(catalog: fixtureCatalog)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: standard, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let model = AccessibilityTabModel(context: context)
        await model.loadIfNeeded()
        #expect(model.browser.stationRows.count == 3)
        #expect(announcer.texts == ["Wczytano 3 stacje."])
        await model.refresh(force: true)
        #expect(model.analysis.analysis == .finished)
        #expect(announcer.texts.last == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")

        // „analiza-udogodnien”: postęp 22 procent i przerwanie przyjęte przez most.
        let slow = UITestBackend(catalog: fixtureCatalog, scenario: .accessibilityAnalysis)
        let slowMock = await slow.uiTransport.mock
        let slowContext = ModelContext(backend: slow, dayClock: FixedDayClock(fixtureToday), announcer: RecordingAnnouncer(), sleep: neverEndingSleep)
        let running = AccessibilityTabModel(context: slowContext)
        let task = Task { await running.loadIfNeeded() }
        // Stan bez indeksu, start i postęp; trzecie odpytanie czeka (analiza w toku).
        #expect(await waitForCalls(slowMock, .a11yIndexStatus, atLeast: 3))
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        #expect(running.analysisSection?.text == "Analizowanie udogodnień…")
        // Sprawdzenie dostawców przy starcie skończone po starcie analizy → analiza od nowa
        // (przebieg 4 na Codemagic). Po ponownym starcie i pierwszym jego odpytaniu (które
        // w atrapie czeka) analiza nadal trwa z postępem 22 procent: nie wraca do 0 procent
        // i nie kończy się odpowiedzią „gotowe” (test na Linuksie, 1 z 2 uruchomień).
        slowContext.dataDidChange(cacheCleared: false)
        let restart = Task { await running.loadIfNeeded() }
        #expect(await waitForCalls(slowMock, .a11yIndexStart, atLeast: 2))
        #expect(await waitForCalls(slowMock, .a11yIndexStatus, atLeast: 4))
        #expect(running.analysis.analysis == .running)
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        await running.perform(.cancel)
        #expect(running.analysisSection?.text == "Przerywanie analizy…")
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        restart.cancel()
        task.cancel()
        await restart.value
        await task.value
    }

    @Test func backgroundAnalysisAtLaunchIsSilentUntilTabIsShown() async {
        // Krok 11: analiza startuje w tle po sprawdzeniu dostawców przy starcie aplikacji,
        // także gdy na ekranie jest inna zakładka — wtedy bez ogłoszeń.
        let standard = UITestBackend(catalog: fixtureCatalog)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: standard, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let maintenance = MaintenanceModel(context: context)
        let model = AccessibilityTabModel(context: context)
        model.announcesWork = false
        await maintenance.updateProviders(automatic: true)
        await model.loadIfNeeded()
        #expect(model.browser.stationRows.count == 3)
        #expect(model.analysis.analysis == .finished)
        #expect(announcer.texts.isEmpty, "w innej zakładce bez ogłoszeń: \(announcer.texts)")
        // „Dostawcy są aktualni.” nie zmienia danych, więc wejście do zakładki niczego nie
        // liczy od nowa (wcześniej druga analiza dawała drugie „Analiza … zakończona”).
        #expect(context.dataRevision == 0)
        model.announcesWork = true
        let mock = await standard.uiTransport.mock
        let starts = await mock.callCount(of: .a11yIndexStart)
        await model.loadIfNeeded()
        #expect(await mock.callCount(of: .a11yIndexStart) == starts)
        #expect(announcer.texts.isEmpty)
        // Zakładka na ekranie: polecenia ogłaszają jak dotąd.
        await model.refresh(force: true)
        #expect(announcer.texts.last == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")
    }

    /// Czeka, aż atrapa dostanie co najmniej `count` wywołań metody — na stan zamiast
    /// stałej liczby `Task.yield()`, której wynik zależał od szeregowania zadań.
    private func waitForCalls(_ mock: MockTransport, _ method: BridgeMethod, atLeast count: Int) async -> Bool {
        for _ in 0..<2000 {
            if await mock.callCount(of: method) >= count { return true }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return await mock.callCount(of: method) >= count
    }

    @Test func newScenariosParseFromLaunchEnvironment() {
        #expect(UITestScenario.allCases.map(\.rawValue) == [
            "standardowy", "blad-listy", "wolny", "analiza-udogodnien", "szukaj-bez-sieci", "szukaj-bledy",
            "kategoria-sport", "wczesniejsze-programy", "szukaj-nowe-stacje", "wczesniejsze-dni",
        ])
        let options = UITestLaunchOptions(environment: ["PROGRAMISTA_UI_SCENARIUSZ": "szukaj-bez-sieci"])
        #expect(options.scenario == .searchOffline)
    }

    // MARK: - Teksty

    @Test func textsAreLiteralShortAndWithoutEmoji() {
        #expect(AccessibilityTabText.filtersHeader == "Udogodnienia")
        #expect(AccessibilityTabText.filterOrder.map(UIText.featureFilterLabel) == ["Audiodeskrypcja", "Język migowy", "Napisy"])
        #expect(AccessibilityTabText.filterOrder.map(AccessibilityTabText.filterIdentifier) == ["filtr-AD", "filtr-JM", "filtr-N"])
        // Krok 11: pole frazy nazywa się jak na desktopie („Szukaj:”), z dodatkową nazwą
        // „Fraza” dla Sterowania głosem.
        #expect(SearchTabText.queryField == "Szukaj")
        #expect(SearchTabText.queryVoiceAlias == "Fraza")
        #expect(SearchTabText.searchButton == "Szukaj")
        #expect(SearchTabText.kindsHeader == "Typy")
        #expect(SearchTabText.showMore == "Pokaż więcej")
        #expect(SearchTabText.hint == "Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.")
        #expect(ContentKind.all.map(UIText.contentKindLabel) == ["Telewizja", "Radio", "TV z udogodnieniami", "Archiwum"])
        #expect(ContentKind.all.map(SearchTabText.kindIdentifier) == ["typ-tv", "typ-radio", "typ-tv_accessibility", "typ-archive"])
        let texts = [
            AccessibilityTabText.filtersHeader, AccessibilityTabText.analysisHeader, AccessibilityTabText.cancelling,
            AccessibilityTabText.cancelled, AccessibilityTabText.notAnalyzed, SearchTabText.queryField,
            SearchTabText.queryVoiceAlias, SearchTabText.searchButton, SearchTabText.kindsHeader, SearchTabText.hint,
            SearchTabText.showMore, SearchTabText.searching, SearchTabText.loadingMore,
            AnalysisSection.Action.cancel.title, AnalysisSection.Action.start.title, AnalysisSection.Action.retry.title,
            "Brak wyników (w pobranych danych). Nie udało się połączyć z serwerem wyszukiwania.",
        ]
        for text in texts {
            #expect(!TranscriptText.containsEmoji(text), "emoji: \(text)")
            #expect(text.count <= TranscriptText.longLabelThreshold, "za długie dla brajla: \(text)")
            #expect(!text.contains("/") && !text.contains("•"), "symbol czytany na głos: \(text)")
        }
    }
}
