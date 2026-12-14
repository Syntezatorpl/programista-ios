import Foundation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Widok wg kategorii i sport na żywo")
struct CategoryBrowserTests {
    @Test func loadsCategoriesWithCounts() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        let model = screens.categories
        await model.load()
        #expect(screens.categoryRows(filter: "").map(\.accessibilityLabel) == ["Popularne, 3 stacje", "Sportowe, 2 stacje"])
        #expect(env.texts == ["Wczytano 2 kategorie."])
        let sport = try #require(model.categories.first { $0.id == "sport" })
        let popular = try #require(model.categories.first { $0.id == "popularne" })
        #expect(model.showsLiveToggle(for: sport))
        #expect(!model.showsLiveToggle(for: popular))
        #expect(screens.stationRows(in: popular, filter: "").map(\.accessibilityLabel) == ["TVP 1", "TVP 2", "Polsat"])
        #expect(model.dayRows(for: Stations.tvp1, in: popular).count == 14)
        #expect(model.dayRows(for: Stations.tvp1, in: popular).first?.accessibilityLabel == "Dziś, wtorek, 8 grudnia")
    }

    @Test func stationFilterHidesCategoriesWithoutMatches() async {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        #expect(screens.categoryRows(filter: "tvp").map(\.accessibilityLabel) == ["Popularne, 2 stacje", "Sportowe, 1 stacja"])
        #expect(screens.categoryRows(filter: "polsat sport").map(\.accessibilityLabel) == ["Sportowe, 1 stacja"])
    }

    @Test func liveOnlyReplacesSportStationsAndDays() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        let model = screens.categories
        await model.load()
        let sport = try #require(model.categories.first { $0.id == "sport" })
        let popular = try #require(model.categories.first { $0.id == "popularne" })
        await model.setLiveOnly(true)
        #expect(model.liveOnly)
        #expect(model.isLiveActive(in: sport))
        #expect(!model.isLiveActive(in: popular))
        #expect(env.texts.last == "Pobrano transmisje na żywo: 3.")
        let stations = screens.stations(in: sport, filter: "")
        #expect(stations.map(\.name) == ["TVP Sport", "Polsat Sport"])
        #expect(model.days(for: stations[0], in: sport) == [day("2026-12-08"), day("2026-12-09")])
        #expect(model.days(for: stations[1], in: sport) == [day("2026-12-08")])
        let list = model.makeProgramList(category: sport, station: stations[0], day: day("2026-12-09"))
        #expect(list.source == .category(categoryId: "sport", station: stations[0], day: day("2026-12-09"), liveOnly: true))
        let popularList = model.makeProgramList(category: popular, station: Stations.tvp1, day: fixtureToday)
        #expect(popularList.source == .category(categoryId: "popularne", station: Stations.tvp1, day: fixtureToday, liveOnly: false))

        await model.setLiveOnly(false)
        #expect(!model.liveOnly)
        #expect(env.texts.last == "Wyłączono filtr programów sportowych na żywo.")
        #expect(screens.stations(in: sport, filter: "").map(\.name) == ["TVP Sport", "Polsat Sport"])
        #expect(model.days(for: stations[1], in: sport).count == 14)
    }

    @Test func liveOnlyErrorTurnsSwitchBackOff() async {
        let env = TestEnvironment()
        let model = CategoryBrowserModel(context: env.context)
        await model.load()
        await env.mock.enqueue(.liveSport, .fixture("error--network.json"))
        await model.setLiveOnly(true)
        #expect(!model.liveOnly)
        #expect(model.liveSport.phase == .idle)
        #expect(env.texts.last == "Błąd: Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.")
    }

    @Test func refreshWithLiveFilterRefetchesBroadcasts() async {
        let env = TestEnvironment()
        let model = CategoryBrowserModel(context: env.context)
        await model.load()
        await model.setLiveOnly(true)
        await model.load(forceRefresh: true)
        let flags = await env.mock.calls(of: .liveSport).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(false), .bool(true)])
    }

    @Test func emptyCategoriesShowTelemanMessage() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.tvCategories, try .result(TvCategories(
            today: fixtureToday, days: [], categories: [],
            emptyMessage: "Teleman.pl nie zwrócił żadnych kategorii kanałów."
        )))
        let model = CategoryBrowserModel(context: env.context)
        await model.load()
        #expect(model.state == .empty(message: "Teleman.pl nie zwrócił żadnych kategorii kanałów."))
        #expect(env.texts == ["Teleman.pl nie zwrócił żadnych kategorii kanałów."])
    }

    @Test func favoriteFromCategoryView() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let popular = try #require(screens.category(id: "popularne"))
        await screens.toggleFavorite(popular.sources[0])
        #expect(screens.stationRows(in: popular, filter: "").first?.accessibilityLabel == "TVP 1, ulubiona")
        #expect(env.texts.last == "Dodano do ulubionych: TVP 1")
    }
}

@MainActor
@Suite("Teraz w TV")
struct NowTvModelTests {
    @Test func sectionsCountersAndStatus() async {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        #expect(model.statusText == "")
        await model.load()
        #expect(model.currentRows.count == 2)
        #expect(model.upcomingRows.count == 1)
        #expect(model.currentHeader == "Teraz, 2 programy")
        #expect(model.upcomingHeader == "Za chwilę, 1 program")
        #expect(model.statusText == "Załadowano programy: 3. Emitowane teraz: 2.")
        #expect(env.texts == ["Załadowano programy: 3. Emitowane teraz: 2."])
        #expect(model.currentRows.map(\.accessibilityLabel) == [
            "od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny",
            "od 19:30 do 20:05, Polsat, Wydarzenia, magazyn informacyjny",
        ])
        #expect(model.upcomingRows.first?.timeColumnText == "20:05–21:40")
        #expect(model.preferredFocusRowID == model.rows.first?.id)
        #expect(model.placeholderText == nil)
        let details = model.makeDetails(for: model.rows[0])
        #expect(details.source == .nowTv(item: model.rows[0].item))
    }

    /// Wiersze powstają raz na zmianę stanu (ładowanie, wynik), choć widok czyta sekcje,
    /// nagłówki i kolejność fokusu wiele razy.
    @Test func rowsAreBuiltOncePerStateChange() async {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        await model.load()
        for _ in 0..<3 {
            _ = (model.currentRows, model.upcomingRows, model.currentHeader, model.upcomingHeader)
            _ = (model.focusIDs, model.preferredFocusID, model.focusSettleToken, model.preferredFocusRowID)
        }
        #expect(model.rowBuilds == 2)
        #expect(model.rows.count == 3)
    }

    @Test func refreshButtonForcesRefresh() async {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        await model.load()
        await model.load(forceRefresh: true)
        let flags = await env.mock.calls(of: .nowTv).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(false), .bool(true)])
    }

    @Test func errorShowsDesktopTexts() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.nowTv, .fixture("error--provider.json"))
        let model = NowTvModel(context: env.context)
        await model.load()
        let message = "Nie udało się odczytać sekcji „Teraz w TV” z serwisu Teleman.pl. Układ strony mógł się zmienić."
        #expect(model.statusText == "Nie udało się pobrać danych.")
        #expect(model.placeholderText == "Błąd:\n\(message)\n\nUżyj przycisku Odśwież, aby spróbować ponownie.")
        #expect(env.texts == ["Błąd: \(message)"])
    }

    @Test func emptyListMessage() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.nowTv, try .result(NowTvResult(
            items: [], statusText: "Załadowano programy: 0. Emitowane teraz: 0.",
            emptyMessage: "Teleman.pl nie zwrócił żadnych programów."
        )))
        let model = NowTvModel(context: env.context)
        await model.load()
        #expect(model.placeholderText == "Teleman.pl nie zwrócił żadnych programów.")
        #expect(model.currentHeader == "Teraz, 0 programów")
        #expect(env.texts == ["Teleman.pl nie zwrócił żadnych programów."])
    }

    @Test func slowLoadShowsLoadingTexts() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = NowTvModel(context: env.context)
        let gate = await env.mock.holdNext(.nowTv)
        let task = Task { await model.load() }
        await gate.waitForArrival()
        #expect(model.statusText == "Pobieranie danych z Teleman.pl…")
        #expect(model.placeholderText == "Pobieranie programów. To może potrwać kilka sekund.")
        #expect(await waitUntil { env.texts == ["Pobieranie danych z Teleman.pl…"] })
        await gate.open()
        await task.value
        #expect(env.texts.count == 2)
    }
}

@MainActor
@Suite("TV z udogodnieniami")
struct TvAccessibilityModelTests {
    func runningStatus(percent: Int, done: Int) -> A11yJobStatus {
        A11yJobStatus(
            jobId: "a11y_index-2", state: .running, phase: .pairs, done: done, total: 18,
            percent: percent, cancelRequested: false, message: "Analizowanie udogodnień…"
        )
    }

    @Test func readyIndexLoadsListsWithoutNewAnalysis() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = TvAccessibilityModel(context: env.context)
        await model.load()
        #expect(model.analysis == .finished)
        #expect(model.browser.stations.value?.count == 3)
        #expect(model.browser.accessibilityIndex?.pairsWithFeatures == 6)
        #expect(await env.mock.callCount(of: .a11yIndexStart) == 0)
        #expect(env.texts == ["Wczytano 3 stacje."])
        #expect(AccessibilityFeature.all.map(model.isFilterEnabled) == [true, true, true])
    }

    @Test func analysisPollsProgressAnnouncesMilestonesAndFinish() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--none.json"))
        await env.mock.enqueue(.a11yIndexStatus, try .result(runningStatus(percent: 10, done: 2)))
        await env.mock.enqueue(.a11yIndexStatus, try .result(runningStatus(percent: 50, done: 9)))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = TvAccessibilityModel(context: env.context)
        await model.load()
        #expect(model.analysis == .finished)
        #expect(env.texts == [
            "Analizowanie udogodnień: 50 procent.",
            "Analiza udogodnień zakończona: 3 stacje, 4 dni.",
        ])
        #expect(model.progressFraction == 1.0)
        #expect(model.progressValueText == "100 procent, krok 18 z 18")
        let polls = await env.mock.calls(of: .a11yIndexStatus)
        #expect(polls.count == 4)
        #expect(polls[1].arguments == .object(["job_id": .string("a11y_index-2"), "wait_ms": .number(800)]))
        #expect(model.browser.days.value?.count == 4)
    }

    @Test func slowAnalysisAnnouncesStart() async throws {
        let env = TestEnvironment(sleep: immediateSleep)
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        let model = TvAccessibilityModel(context: env.context)
        let gate = await env.mock.holdNext(.a11yIndexStatus)
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let task = Task { await model.startAnalysis() }
        await gate.waitForArrival()
        #expect(model.isAnalyzing)
        #expect(await waitUntil { env.texts.contains("Analizowanie udogodnień…") })
        await gate.open()
        await task.value
        #expect(env.texts.first == "Analizowanie udogodnień…")
        #expect(env.texts.last == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")
    }

    @Test func cancelStopsAnalysis() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        let model = TvAccessibilityModel(context: env.context)
        let gate = await env.mock.holdNext(.a11yIndexStatus)
        await env.mock.enqueue(.a11yIndexStatus, try .result(runningStatus(percent: 0, done: 0)))
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--cancelled.json"))
        let task = Task { await model.startAnalysis() }
        await gate.waitForArrival()
        await model.cancelAnalysis()
        let cancel = try #require(await env.mock.calls(of: .a11yIndexCancel).first)
        #expect(cancel.arguments == .object(["job_id": .string("a11y_index-2")]))
        #expect(model.job?.cancelRequested == true)
        await gate.open()
        await task.value
        #expect(model.analysis == .cancelled)
        #expect(env.texts == ["Przerwano analizowanie udogodnień."])
        #expect(model.progressValueText == "22 procent, krok 4 z 18")
    }

    @Test func failedJobShowsError() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        let model = TvAccessibilityModel(context: env.context)
        await env.mock.enqueue(.a11yIndexStatus, try .result(A11yJobStatus(
            jobId: "a11y_index-2", state: .failed, phase: .failed, message: "Błąd sieci: timeout",
            error: BridgeErrorPayload(code: "network", message: "Błąd sieci: timeout")
        )))
        await model.startAnalysis()
        #expect(model.analysis == .failed)
        #expect(model.analysisError?.code == .network)
        #expect(model.statusText == "Błąd: Błąd sieci: timeout")
        #expect(env.texts == ["Błąd: Błąd sieci: timeout"])
    }

    @Test func forceRefreshStartsRebuildWithForce() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStart, .fixture("a11y_index_start.json"))
        let model = TvAccessibilityModel(context: env.context)
        await model.startAnalysis(forceRefresh: true, rebuild: true)
        let start = await env.mock.calls(of: .a11yIndexStart).first
        #expect(start?.arguments == .object(["force_refresh": .bool(true), "rebuild": .bool(true)]))
    }

    @Test func filterChangeIsSavedAndReloadsLists() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        let model = TvAccessibilityModel(context: env.context)
        await model.load()
        await env.mock.enqueue(.setSettings, try .result(Settings(tvAccessibilityFilters: AccessibilityFilters(ad: true, jm: false, n: true))))
        await model.setFilter(.signLanguage, enabled: false)
        #expect(!model.isFilterEnabled(.signLanguage))
        #expect(model.isFilterEnabled(.audioDescription))
        #expect(env.context.accessibilityFiltersRevision == 1)
        let save = try #require(await env.mock.calls(of: .setSettings).first)
        #expect(save.arguments == .object(["tv_accessibility_filters": .object([
            "ad": .bool(true), "jm": .bool(false), "n": .bool(true),
        ])]))
        #expect(await env.mock.callCount(of: .listSources) == 2)
    }

    @Test func failedFilterSaveRevertsCheckbox() async {
        let env = TestEnvironment()
        let model = TvAccessibilityModel(context: env.context)
        await env.mock.enqueue(.setSettings, .fixture("error--io.json"))
        await model.setFilter(.subtitles, enabled: false)
        #expect(model.isFilterEnabled(.subtitles))
        #expect(env.texts == ["Nie udało się zapisać filtrów."])
        #expect(env.context.accessibilityFiltersRevision == 0)
    }
}
