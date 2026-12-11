import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 19: kanał z przełącznikiem „Pokaż tylko programy na żywo” to kanał z kategorii Sport
/// Teleman.pl (decyzja właściciela z 2026-12-10), a „sport” w nazwie zostaje tylko jako cichy
/// zapas bez listy stacji kategorii. Dane: kategoria „Sportowe” z mostu na Windows, 2026-12-09
/// (dziennik, „Krok 18”): 25 stacji ze słowem „sport” i 5 bez niego.
enum SportCategoryData {
    static func teleman(_ name: String) -> Station {
        Station(providerId: "teleman", sourceId: name.replacingOccurrences(of: " ", with: "-"), name: name, isFavorite: false)
    }

    /// Pięć stacji kategorii Sport bez „sport” w nazwie (odpowiedź 1 właściciela: „Tak”).
    static let withoutSportInName = ["CANAL+ Extra 1", "CANAL+ Extra 2", "CANAL+ Extra 3", "CANAL+ Extra 4", "Extreme Channel"]

    /// Kanały z transmisjami na żywo spoza kategorii (odpowiedź 2 właściciela: „Nie”).
    static let liveOutsideCategory = ["TVN", "TVP 1", "TVP Polonia", "CANAL+ 360", "TV 6", "CANAL+ Premium"]

    static let withSportInName = [
        "CANAL+ Sport", "CANAL+ Sport 2", "CANAL+ Sport 3", "CANAL+ Sport 4", "CANAL+ Sport 5",
        "Eleven Sports 1", "Eleven Sports 2", "Eleven Sports 3", "Eleven Sports 4",
        "Eurosport 1", "Eurosport 2", "Eurosport 3", "Eurosport 4",
        "Polsat Sport 1", "Polsat Sport 2", "Polsat Sport 3",
        "Polsat Sport Extra 1", "Polsat Sport Extra 2", "Polsat Sport Extra 3", "Polsat Sport Extra 4",
        "Polsat Sport Fight", "Polsat Sport Premium 1", "Polsat Sport Premium 2", "SportKlub", "TVP Sport",
    ]

    static var sportCategory: TvCategory {
        TvCategory(
            id: "sport", name: "Sportowe", liveFilter: true,
            sources: (withSportInName + withoutSportInName).map(teleman)
        )
    }

    static var categories: TvCategories {
        TvCategories(
            today: fixtureToday, days: [fixtureToday],
            categories: [
                TvCategory(id: "popularne", name: "Popularne", sources: liveOutsideCategory.map(teleman)),
                sportCategory,
            ]
        )
    }

    static var stations: SportCategoryStations {
        SportCategoryStations(stations: sportCategory.sources)
    }

    static func favorite(_ name: String) -> Station {
        let station = teleman(name)
        return Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"\#(station.sourceId)"}"#, name: "TV: \(name)",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: station.sourceId, name: name)
        )
    }

    static func searchSource(_ name: String, kind: ContentKind = .tv, label: String = "Telewizja") -> SearchSource {
        SearchSource(providerId: "teleman", sourceId: teleman(name).sourceId, name: name, kind: kind, kindLabel: label)
    }
}

@MainActor
@Suite("Krok 19: reguła kanału sportowego według kategorii Sport")
struct LiveSportCategoryRuleTests {
    @Test func categoryStationsFromBridgeResponse() throws {
        let fixture: TvCategories = try fixtureResult("tv_categories.json")
        let stations = try #require(SportCategoryStations(categories: fixture), "kategoria z live_filter")
        #expect(stations.ids == [SportStations.tvpSport.id, SportStations.polsatSport.id])
        // Bez kategorii Sport (albo z pustą) — brak listy, czyli zapas po nazwie.
        var withoutSport = fixture
        withoutSport.categories.removeAll(where: \.liveFilter)
        #expect(SportCategoryStations(categories: withoutSport) == nil)
        var emptySport = fixture
        emptySport.categories = fixture.categories.map { category in
            var copy = category
            if copy.liveFilter { copy.sources = [] }
            return copy
        }
        #expect(SportCategoryStations(categories: emptySport) == nil)
    }

    @Test func fiveCategoryStationsWithoutSportInNameHaveToggle() {
        let stations = SportCategoryData.stations
        for name in SportCategoryData.withoutSportInName {
            let station = SportCategoryData.teleman(name)
            #expect(!LiveSportChannels.isSportChannel(name: name), "\(name): bez „sport” w nazwie")
            let channel = LiveSportChannels.channel(for: station, kind: .tv, sportStations: stations)
            #expect(channel == LiveSportChannel(id: station.id, name: name), "\(name): przełącznik z kategorii")
            #expect(LiveSportChannels.channel(for: station, kind: .tv) == nil, "\(name): bez listy kategorii — zapas po nazwie")
        }
        for name in SportCategoryData.withSportInName {
            #expect(LiveSportChannels.channel(for: SportCategoryData.teleman(name), kind: .tv, sportStations: stations) != nil, "\(name)")
        }
    }

    @Test func liveChannelsOutsideCategoryHaveNoToggle() {
        let stations = SportCategoryData.stations
        for name in SportCategoryData.liveOutsideCategory {
            let station = SportCategoryData.teleman(name)
            #expect(LiveSportChannels.channel(for: station, kind: .tv, sportStations: stations) == nil, "\(name)")
            #expect(LiveSportChannels.channel(for: SportCategoryData.favorite(name), kind: .favorites, sportStations: stations) == nil, "\(name) w Ulubionych")
            #expect(LiveSportChannels.channel(for: SportCategoryData.searchSource(name), sportStations: stations) == nil, "\(name) w Szukaj")
        }
        // Z listą kategorii „sport” w nazwie nie wystarcza (np. stacja innego dostawcy spoza kategorii).
        let outside = Station(providerId: "inny", sourceId: "sport-24", name: "Sport 24", isFavorite: false)
        #expect(LiveSportChannels.channel(for: outside, kind: .tv, sportStations: stations) == nil)
        #expect(LiveSportChannels.channel(for: outside, kind: .tv) != nil, "bez listy — zapas po nazwie")
    }

    @Test func membershipByIdThenName() {
        let stations = SportCategoryData.stations
        // Inny dostawca albo identyfikator, ta sama nazwa (np. wynik wyszukiwania) — po nazwie.
        #expect(stations.contains(id: StationID(providerId: "tvp-vod-live", sourceId: "x"), name: " canal+ extra 2 "))
        #expect(stations.contains(id: StationID(providerId: "teleman", sourceId: "Extreme-Channel"), name: "Inna nazwa"))
        #expect(!stations.contains(id: StationID(providerId: "teleman", sourceId: "TVN"), name: "TVN"))
    }

    @Test func favoritesAndSearchFollowCategory() throws {
        let stations = SportCategoryData.stations
        let favorite = SportCategoryData.favorite("CANAL+ Extra 1")
        let channel = try #require(LiveSportChannels.channel(for: favorite, kind: .favorites, sportStations: stations))
        #expect(channel == LiveSportChannel(id: StationID(providerId: "teleman", sourceId: "CANAL+-Extra-1"), name: "CANAL+ Extra 1"))
        // Radio w Ulubionych — bez przełącznika, nawet gdyby nazwa była na liście.
        let radio = Station(
            providerId: "favorites", sourceId: #"{"k":"radio","p":"x","s":"e"}"#, name: "Radio: Extreme Channel",
            favorite: FavoriteEntry(kind: .radio, providerId: "x", sourceId: "e", name: "Extreme Channel")
        )
        #expect(LiveSportChannels.channel(for: radio, kind: .favorites, sportStations: stations) == nil)

        let search = SportCategoryData.searchSource("Extreme Channel")
        #expect(LiveSportChannels.channel(for: search, sportStations: stations)?.name == "Extreme Channel")
        let suffixed = SearchSource(
            providerId: "teleman", sourceId: "Extreme-Channel", name: "Extreme Channel (Telewizja)", kind: .tv, kindLabel: "Telewizja"
        )
        #expect(LiveSportChannels.channel(for: suffixed, sportStations: stations)?.name == "Extreme Channel", "bez dopisku typu")
        let archive = SportCategoryData.searchSource("Extreme Channel", kind: .archive, label: "Archiwum")
        #expect(LiveSportChannels.channel(for: archive, sportStations: stations) == nil)
    }
}

@MainActor
@Suite("Krok 19: lista stacji kategorii Sport w filtrze aplikacji")
struct LiveSportCategoryLoadingTests {
    @Test func loadedOnceSilentlyAndUsedEverywhere() async throws {
        let env = TestEnvironment()
        let filter = env.context.liveSportFilter
        await env.mock.setDefault(.tvCategories, try .result(SportCategoryData.categories))
        let extra = SportCategoryData.teleman("CANAL+ Extra 1")
        let tvn = SportCategoryData.teleman("TVN")

        // Przed pobraniem: zapas po nazwie.
        #expect(!StationDaysModel(kind: .tv, station: extra, context: env.context).showsLiveToggle)
        #expect(StationDaysModel(kind: .tv, station: SportStations.eurosport, context: env.context).showsLiveToggle)

        await filter.loadSportStationsIfNeeded()
        await filter.loadSportStationsIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 1, "pobierana raz")
        let flags = await env.mock.calls(of: .tvCategories).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(false)], "z cache rdzenia")
        #expect(env.texts.isEmpty, "po cichu, bez ogłoszeń")

        #expect(StationDaysModel(kind: .tv, station: extra, context: env.context).showsLiveToggle)
        #expect(!StationDaysModel(kind: .tv, station: tvn, context: env.context).showsLiveToggle)
        #expect(ProgramListModel(source: .schedule(kind: .tv, station: extra, day: fixtureToday), context: env.context).showsLiveToggle)
        #expect(!ProgramListModel(source: .schedule(kind: .tv, station: tvn, day: fixtureToday), context: env.context).showsLiveToggle)
        let favorite = SportCategoryData.favorite("Extreme Channel")
        #expect(StationDaysModel(kind: .favorites, station: favorite, context: env.context).showsLiveToggle)
        #expect(ProgramListModel(source: .schedule(kind: .favorites, station: favorite, day: fixtureToday), context: env.context).showsLiveToggle)
        let search = SportCategoryData.searchSource("CANAL+ Extra 4")
        #expect(ProgramListModel(source: .search(searchId: "s", source: search, day: fixtureToday), context: env.context).showsLiveToggle)
        let tvnSearch = SportCategoryData.searchSource("TVN")
        #expect(!ProgramListModel(source: .search(searchId: "s", source: tvnSearch, day: fixtureToday), context: env.context).showsLiveToggle)
        // Radio, udogodnienia i widok „wg kategorii” bez zmian.
        #expect(!StationDaysModel(kind: .radio, station: extra, context: env.context).showsLiveToggle)
        #expect(!StationDaysModel(kind: .tvAccessibility, station: extra, context: env.context).showsLiveToggle)
        #expect(!ProgramListModel(source: .category(categoryId: "sport", station: extra, day: fixtureToday, liveOnly: false), context: env.context).showsLiveToggle)
    }

    @Test func searchSourceDaysFollowCategory() async throws {
        let env = TestEnvironment()
        await env.mock.setDefault(.tvCategories, try .result(SportCategoryData.categories))
        await env.context.liveSportFilter.loadSportStationsIfNeeded()
        let search = SearchModel(context: env.context)
        #expect(search.makeSourceDays(SportCategoryData.searchSource("CANAL+ Extra 3")).showsLiveToggle)
        #expect(!search.makeSourceDays(SportCategoryData.searchSource("TVP Polonia")).showsLiveToggle)
        #expect(!search.makeSourceDays(SportCategoryData.searchSource("CANAL+ Extra 3", kind: .tvAccessibility, label: "TV z udogodnieniami")).showsLiveToggle)
    }

    @Test func failureKeepsNameRuleAndRetriesOnChannelEntry() async throws {
        let env = TestEnvironment()
        let filter = env.context.liveSportFilter
        await env.mock.enqueue(.tvCategories, .fixture("error--network.json"))
        await env.mock.setDefault(.tvCategories, try .result(SportCategoryData.categories))

        await filter.loadSportStationsIfNeeded()
        #expect(filter.sportStations.phase == .failed)
        #expect(env.texts.isEmpty, "błąd bez ogłoszenia — zostaje zapas po nazwie")
        let extra = SportCategoryData.teleman("CANAL+ Extra 1")
        let model = StationDaysModel(kind: .tv, station: extra, context: env.context)
        #expect(!model.showsLiveToggle)

        // Wejście na ekran kanału: ponowna próba w tle; przełącznik pojawia się, gdy lista dotrze.
        await model.loadIfNeeded()
        #expect(await waitUntil { filter.sportStations.value != nil })
        #expect(model.showsLiveToggle)
        #expect(model.rowFocusIDs.first == SportStations.toggleID)
        #expect(env.texts == ["Wczytano 14 dni."], "bez ogłoszenia o przełączniku")
        #expect(await env.mock.callCount(of: .tvCategories) == 2)

        // Kolejne wejście — lista już jest, bez pobierania.
        await StationDaysModel(kind: .tv, station: extra, context: env.context).loadIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 2)
    }

    @Test func noRetryWithoutFailureOrForOtherKinds() async {
        let env = TestEnvironment()
        await StationDaysModel(kind: .tv, station: Stations.tvp1, context: env.context).loadIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 0, "przed startem aplikacji nic nie pobiera")
        await env.mock.enqueue(.tvCategories, .fixture("error--network.json"))
        await env.context.liveSportFilter.loadSportStationsIfNeeded()
        await StationDaysModel(kind: .radio, station: Stations.jedynka, context: env.context).loadIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 1, "Radio nie ponawia")
    }

    @Test func shownToggleStaysOnItsScreen() async throws {
        let env = TestEnvironment()
        // Stacja ze słowem „sport”, której nie ma w kategorii: przełącznik z zapasu po nazwie.
        let other = Station(providerId: "inny", sourceId: "sport-24", name: "Sport 24", isFavorite: false)
        let model = StationDaysModel(kind: .tv, station: other, context: env.context)
        let list = ProgramListModel(source: .schedule(kind: .tv, station: other, day: fixtureToday), context: env.context)
        #expect(model.showsLiveToggle && list.showsLiveToggle)
        await env.mock.setDefault(.tvCategories, try .result(SportCategoryData.categories))
        await env.context.liveSportFilter.loadSportStationsIfNeeded()
        #expect(model.showsLiveToggle && list.showsLiveToggle, "raz pokazany nie znika z ekranu (fokus)")
        #expect(!StationDaysModel(kind: .tv, station: other, context: env.context).showsLiveToggle, "nowe wejście — reguła kategorii")
    }

    @Test func categoryViewRefreshesStationList() async throws {
        let env = TestEnvironment()
        let filter = env.context.liveSportFilter
        let categories = CategoryBrowserModel(context: env.context)
        await categories.load()
        #expect(filter.sportStations.value?.ids == [SportStations.tvpSport.id, SportStations.polsatSport.id])
        // Nowa odpowiedź (np. „Odśwież” w widoku kategorii) zastępuje listę.
        await env.mock.enqueue(.tvCategories, try .result(SportCategoryData.categories))
        await categories.load(forceRefresh: true)
        #expect(filter.sportStations.value?.ids.count == 30)
        #expect(await env.mock.callCount(of: .tvCategories) == 2)
        await filter.loadSportStationsIfNeeded()
        #expect(await env.mock.callCount(of: .tvCategories) == 2, "lista już jest")
    }
}

@MainActor
@Suite("Krok 19: atrapa testu interfejsu z kategorią Sport")
struct LiveSportCategoryScenarioTests {
    @Test func sportCategoryScenarioAddsPolsat() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .sportCategory)
        let result = try await backend.tvCategories(forceRefresh: false)
        let stations = try #require(SportCategoryStations(categories: result))
        #expect(stations.contains(id: StationID(providerId: "teleman", sourceId: "Polsat"), name: "Polsat"))
        #expect(stations.ids.count == 3)
        #expect(result.categories.first(where: \.liveFilter)?.count == 3)
        #expect(!stations.contains(id: Stations.tvp1.id, name: Stations.tvp1.name))
        #expect(UITestLaunchOptions(environment: ["PROGRAMISTA_UI_SCENARIUSZ": "kategoria-sport"]).scenario == .sportCategory)
        // Standardowa atrapa: kategoria Sport z przykładu (TVP Sport, Polsat Sport).
        let standard = try await UITestBackend(catalog: fixtureCatalog).tvCategories(forceRefresh: false)
        #expect(SportCategoryStations(categories: standard)?.ids.count == 2)
    }
}
