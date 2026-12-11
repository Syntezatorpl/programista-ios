import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 8: logika ekranów „Teraz w TV” i widoku „wg kategorii” bez SwiftUI — wczytanie
/// przy pierwszym wejściu, fokus VoiceOver, kolumny wiersza, filtr stacji zakładki
/// w kategoriach, odświeżenie kategorii razem z ekranem głównym, przełącznik „na żywo”,
/// ulubione zgodne z innymi zakładkami, teksty.
@MainActor
@Suite("Teraz w TV i kategorie — interfejs")
struct TelevisionInterfaceTests {
    // MARK: teksty

    @Test func textsAreLiteralShortAndReadable() {
        #expect(NowTvText.title == "Teraz w TV")
        #expect(NowTvText.entryHint == "Pokaż programy emitowane teraz i rozpoczynające się za chwilę")
        #expect(NowTvText.description == "Programy emitowane teraz oraz rozpoczynające się w ciągu najbliższych dwóch godzin.")
        #expect(CategoryText.liveOnlyToggle == "Pokaż tylko programy na żywo")
        #expect(CategoryText.liveOnlyHint == "Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl")
        #expect(CategoryText.stationCount(1) == "1 stacja")
        #expect(CategoryText.stationCount(3) == "3 stacje")
        #expect(CategoryText.stationCount(0) == "0 stacji")
        let texts = [
            NowTvText.title, NowTvText.entryHint, NowTvText.description, CategoryText.categoriesHeader,
            CategoryText.liveOnlyToggle, CategoryText.liveOnlyHint, CategoryText.noLiveBroadcasts,
        ]
        for text in texts {
            #expect(!TranscriptText.containsEmoji(text), "\(text)")
            #expect(!text.contains("/"), "ukośnik byłby czytany na głos: \(text)")
            #expect(text.count <= TranscriptText.longLabelThreshold, "za długi tekst: \(text)")
        }
    }

    // MARK: Teraz w TV

    @Test func nowTvLoadsOnceAndStartsAtFirstSectionHeader() async throws {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        #expect(model.focusIDs.isEmpty)
        #expect(model.preferredFocusID == nil)
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .nowTv) == 1, "powrót ze szczegółów nie wczytuje ponownie")
        #expect(await env.mock.calls(of: .nowTv).first?.arguments["force_refresh"] == .bool(false))
        #expect(model.focusIDs == [
            "teraz:naglowek-teraz",
            "teraz:teleman/TVP-1|19:30|Wiadomości|0",
            "teraz:teleman/Polsat|19:30|Wydarzenia|0",
            "teraz:naglowek-za-chwile",
            "teraz:teleman/TVP-2|20:05|Film na dobranoc|0",
        ])
        #expect(model.preferredFocusID == "teraz:naglowek-teraz")
        #expect(NowTvModel.headerFocusID(current: false) == "teraz:naglowek-za-chwile")

        let upcoming = try #require(model.upcomingRows.first)
        model.selectedRowID = upcoming.id
        #expect(model.preferredFocusID == "teraz:teleman/TVP-2|20:05|Film na dobranoc|0")
        #expect(model.makeDetails(for: upcoming).headerAccessibilityLabel == "Film na dobranoc, TVP 2, od 20:05 do 21:40")
    }

    @Test func nowTvRowColumns() async throws {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        await model.load()
        let first = try #require(model.currentRows.first)
        #expect(first.timeColumnText == "19:30–20:05")
        #expect(first.stationText == "TVP 1")
        #expect(first.titleText == "Wiadomości")
        #expect(first.subtitleText == "magazyn informacyjny")
        #expect(first.accessibilityLabel == "od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny")
        #expect(model.upcomingRows.first?.subtitleText == nil)
        #expect(NowTvText.timeColumn(start: time("20:05"), end: nil) == "od 20:05")
        #expect(NowTvText.timeColumn(start: nil, end: nil) == "")
    }

    @Test func nowTvErrorHasMessageAndNoRows() async throws {
        let env = TestEnvironment()
        let model = NowTvModel(context: env.context)
        await model.load()
        let token = model.focusSettleToken
        await env.mock.enqueue(.nowTv, .fixture("error--network.json"))
        await model.load(forceRefresh: true)
        #expect(model.focusIDs.isEmpty)
        #expect(model.preferredFocusID == nil)
        #expect(model.focusSettleToken != token)
        #expect(model.statusText == "Nie udało się pobrać danych.")
        #expect(model.placeholderText == "Błąd:\nNie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.\n\nUżyj przycisku Odśwież, aby spróbować ponownie.")
        #expect(env.texts.last == "Błąd: Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.")
        #expect(await env.mock.calls(of: .nowTv).last?.arguments["force_refresh"] == .bool(true))
    }

    // MARK: wg kategorii

    @Test func registryKeepsOneModelPerTelevisionBrowser() {
        let env = TestEnvironment()
        let browser = ScheduleBrowserModel(kind: .tv, context: env.context)
        let first = CategoryScreensRegistry.model(for: browser, context: env.context)
        #expect(CategoryScreensRegistry.model(for: browser, context: env.context) === first)
        let other = ScheduleBrowserModel(kind: .tv, context: env.context)
        #expect(CategoryScreensRegistry.model(for: other, context: env.context) !== first)
    }

    @Test func categoryRowsFollowTheTabFilterAndLoadOnce() async {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.refreshIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 0, "przed pierwszym wejściem nic się nie wczytuje")
        await screens.loadIfNeeded()
        #expect(env.texts == ["Wczytano 2 kategorie."])
        #expect(screens.categoryRows(filter: "").map(\.accessibilityLabel) == ["Popularne, 3 stacje", "Sportowe, 2 stacje"])
        #expect(screens.categoryRows(filter: "").map { CategoryScreensModel.focusID($0) } == ["kategoria:popularne", "kategoria:sport"])
        #expect(screens.categoryRows(filter: "  TVP ").map(\.accessibilityLabel) == ["Popularne, 2 stacje", "Sportowe, 1 stacja"])
        #expect(screens.categoryRows(filter: "polsat sport").map(\.accessibilityLabel) == ["Sportowe, 1 stacja"])
        #expect(screens.categoryRows(filter: "nie ma takiej").isEmpty)

        await screens.loadIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 1)
        env.context.dataDidChange(cacheCleared: false)
        await screens.loadIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 2, "po aktualizacji dostawców — od nowa")
    }

    @Test func browserRefreshReloadsCategories() async {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.browserReloadStarted()
        #expect(await env.mock.callCount(of: .tvCategories) == 0, "przed pierwszym wczytaniem nic")
        await screens.load()
        await screens.browserReloadStarted()
        env.context.dataDidChange(cacheCleared: false)
        await screens.browserReloadStarted()
        let flags = await env.mock.calls(of: .tvCategories).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(false), .bool(true), .bool(false)], "„Odśwież” — wymuszone; po zmianie danych — zwykłe")
        #expect(env.texts == ["Wczytano 2 kategorie.", "Wczytano 2 kategorie.", "Wczytano 2 kategorie."])
    }

    @Test func sportStationsWithLiveToggleDaysAndPrograms() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let sport = try #require(screens.category(id: "sport"))
        let popular = try #require(screens.category(id: "popularne"))
        let stations = screens.makeStations(category: sport)
        #expect(stations.title == "Sportowe")
        #expect(stations.showsLiveToggle)
        #expect(!screens.makeStations(category: popular).showsLiveToggle)
        #expect(screens.makeStations(category: popular).focusIDs(filter: "").first == "stacja:teleman/TVP-1")
        #expect(stations.focusIDs(filter: "") == ["kategoria:na-zywo", "stacja:teleman/TVP-Sport", "stacja:teleman/Polsat-Sport"])
        #expect(stations.preferredFocusID(filter: "") == "stacja:teleman/TVP-Sport")
        #expect(stations.stationRows(filter: "polsat").map(\.accessibilityLabel) == ["Polsat Sport"])
        #expect(stations.stationRows(filter: "").first?.favoriteActionName == "Dodaj do ulubionych")

        let token = stations.focusSettleToken(filter: "")
        env.announcer.removeAll()
        await stations.setLiveOnly(true)
        #expect(stations.liveOnly)
        #expect(!stations.isLoadingLive)
        #expect(env.texts == ["Pobrano transmisje na żywo: 3."])
        #expect(stations.focusSettleToken(filter: "") != token)

        let tvpSport = try #require(stations.stationRows(filter: "").first?.station)
        let days = stations.makeDays(station: tvpSport)
        #expect(days.title == "TVP Sport")
        #expect(days.dayRows.map(\.accessibilityLabel) == ["Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia"])
        #expect(days.rowFocusIDs == ["dzien:2026-12-08", "dzien:2026-12-09"])
        #expect(days.preferredFocusRowID == "dzien:2026-12-08")
        days.selectedDay = day("2026-12-09")
        #expect(days.preferredFocusRowID == "dzien:2026-12-09")
        #expect(days.makeProgramList(day: day("2026-12-09")).source
            == .category(categoryId: "sport", station: tvpSport, day: day("2026-12-09"), liveOnly: true))

        stations.selectedStationID = tvpSport.id
        await stations.setLiveOnly(false)
        #expect(env.texts.last == "Wyłączono filtr programów sportowych na żywo.")
        #expect(days.dayRows.count == 14)
        #expect(stations.preferredFocusID(filter: "") == "stacja:teleman/TVP-Sport")

        // Kategoria zniknęła po ponownym wczytaniu: ekrany zostają czytelne.
        await env.mock.enqueue(.tvCategories, try .result(TvCategories(today: fixtureToday, days: [], categories: [])))
        await screens.load()
        #expect(stations.title == "Sportowe")
        #expect(stations.stationRows(filter: "").isEmpty)
        #expect(stations.emptyText() == "Brak stacji.")
        #expect(days.dayRows.isEmpty)
        #expect(days.makeProgramList(day: fixtureToday).source
            == .category(categoryId: "sport", station: tvpSport, day: fixtureToday, liveOnly: false))
    }

    @Test func emptyLiveListUsesTelemanMessage() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let sport = try #require(screens.category(id: "sport"))
        let stations = screens.makeStations(category: sport)
        #expect(stations.emptyText() == "Brak stacji.")
        await env.mock.enqueue(.liveSport, try .result(LiveSport(
            today: fixtureToday, sources: [], items: [], statusText: "Pobrano transmisje na żywo: 0."
        )))
        await stations.setLiveOnly(true)
        #expect(stations.stationRows(filter: "").isEmpty)
        #expect(stations.emptyText() == "Teleman.pl nie zwrócił transmisji na żywo.")
        #expect(stations.focusIDs(filter: "") == ["kategoria:na-zywo"])
        #expect(stations.preferredFocusID(filter: "") == "kategoria:na-zywo")
        #expect(screens.categoryRows(filter: "").map(\.accessibilityLabel) == ["Popularne, 3 stacje", "Sportowe, 0 stacji"])
    }

    @Test func favoritesFollowThisViewAndOtherTabs() async throws {
        let env = TestEnvironment()
        let screens = CategoryScreensModel(context: env.context)
        await screens.load()
        let popular = try #require(screens.category(id: "popularne"))
        let tvp1 = try #require(screens.stationRows(in: popular, filter: "").first)
        #expect(tvp1.accessibilityLabel == "TVP 1")

        await screens.toggleFavorite(tvp1.station)
        #expect(screens.stationRows(in: popular, filter: "").first?.accessibilityLabel == "TVP 1, ulubiona")
        #expect(screens.stationRows(in: popular, filter: "").first?.favoriteActionName == "Usuń z ulubionych")
        #expect(env.texts.last == "Dodano do ulubionych: TVP 1")
        #expect(env.context.favoritesRevision == 1)
        await env.mock.clearCalls()
        await screens.refreshIfNeeded()
        #expect(await env.mock.calls.isEmpty, "zmiana z tego widoku nie wymaga uzgadniania")

        // Świeża lista kategorii ma `is_favorite` z mostu (atrapa: TVP 1 nie jest ulubiona).
        await screens.load()
        #expect(screens.stationRows(in: popular, filter: "").first?.accessibilityLabel == "TVP 1")

        // Zmiana w innej zakładce: stan z `favorites_list` (przykład: TVP 1 jest ulubiona).
        env.context.favoritesDidChange()
        await screens.refreshIfNeeded()
        #expect(await env.mock.callCount(of: .favoritesList) == 1)
        #expect(screens.stationRows(in: popular, filter: "").map(\.accessibilityLabel) == ["TVP 1, ulubiona", "TVP 2", "Polsat"])

        // Stacje z transmisjami na żywo też.
        let sport = try #require(screens.category(id: "sport"))
        await screens.categories.setLiveOnly(true)
        let live = try #require(screens.stationRows(in: sport, filter: "").first)
        await screens.toggleFavorite(live.station)
        #expect(screens.stationRows(in: sport, filter: "").first?.accessibilityLabel == "TVP Sport, ulubiona")
    }
}
