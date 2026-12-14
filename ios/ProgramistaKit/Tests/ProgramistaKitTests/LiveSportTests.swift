import Foundation
import Testing

@testable import ProgramistaKit

/// Stacje sportowe z przykładów (lista transmisji `live_sport.json`: TVP Sport 2026-12-08
/// 18:00 i 2026-12-09 20:45, Polsat Sport 2026-12-08 17:30).
enum SportStations {
    static let tvpSport = Station(providerId: "teleman", sourceId: "TVP-Sport", name: "TVP Sport", isFavorite: false)
    static let polsatSport = Station(providerId: "teleman", sourceId: "Polsat-Sport", name: "Polsat Sport", isFavorite: false)
    /// Kanał sportowy, którego nie ma na liście transmisji.
    static let eurosport = Station(providerId: "teleman", sourceId: "Eurosport", name: "Eurosport 1", isFavorite: false)

    static let toggleID = "kanal:na-zywo"
}

@MainActor
@Suite("Kanały sportowe: reguła po nazwie i dopasowanie do listy transmisji")
struct LiveSportChannelRuleTests {
    @Test func sportInNameAnyCaseAndInsideWords() {
        for name in [
            "Polsat Sport 1", "Eleven Sports 2", "Eurosport 1", "SportKlub", "CANAL+ Sport 5", "TVP SPORT",
            "Polsat Sport Extra 4", "TV: Polsat Sport",
        ] {
            #expect(LiveSportChannels.isSportChannel(name: name), "\(name)")
        }
        for name in ["TVP 1", "Polsat", "CANAL+ Extra 1", "Extreme Channel", "TVN", "Spor t", ""] {
            #expect(!LiveSportChannels.isSportChannel(name: name), "\(name)")
        }
    }

    @Test func channelForStationsByKind() throws {
        let tv = try #require(LiveSportChannels.channel(for: SportStations.tvpSport, kind: .tv))
        #expect(tv == LiveSportChannel(id: StationID(providerId: "teleman", sourceId: "TVP-Sport"), name: "TVP Sport"))
        #expect(LiveSportChannels.channel(for: Stations.tvp1, kind: .tv) == nil)
        // Radio i udogodnienia: transmisje są z Teleman.pl (Telewizja).
        let radio = Station(providerId: "polskieradio", sourceId: "sport", name: "Radio Sport")
        #expect(LiveSportChannels.channel(for: radio, kind: .radio) == nil)
        let a11y = Station(providerId: "tvp", sourceId: "tvp-sport", name: "TVP Sport")
        #expect(LiveSportChannels.channel(for: a11y, kind: .tvAccessibility) == nil)

        // Ulubione: identyfikator stacji Telewizji z wpisu, nazwa bez prefiksu.
        let favorite = Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"TVP-Sport"}"#, name: "TV: TVP Sport",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-Sport", name: "TVP Sport")
        )
        #expect(LiveSportChannels.channel(for: favorite, kind: .favorites) == tv)
        let unnamed = Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"TVP-Sport"}"#, name: "TV: TVP Sport",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-Sport")
        )
        #expect(LiveSportChannels.channel(for: unnamed, kind: .favorites)?.name == "TVP Sport")
        let radioFavorite = Station(
            providerId: "favorites", sourceId: #"{"k":"radio","p":"x","s":"sport"}"#, name: "Radio: Radio Sport",
            favorite: FavoriteEntry(kind: .radio, providerId: "x", sourceId: "sport", name: "Radio Sport")
        )
        #expect(LiveSportChannels.channel(for: radioFavorite, kind: .favorites) == nil)
    }

    @Test func channelForSearchSources() throws {
        let tv = SearchSource(providerId: "teleman", sourceId: "TVP-Sport", name: "TVP Sport (Telewizja)", kind: .tv, kindLabel: "Telewizja")
        let channel = try #require(LiveSportChannels.channel(for: tv))
        #expect(channel.id == StationID(providerId: "teleman", sourceId: "TVP-Sport"))
        #expect(channel.name == "TVP Sport", "bez dopisku typu")
        let a11y = SearchSource(providerId: "tvp", sourceId: "sport", name: "TVP Sport (TV z udogodnieniami)", kind: .tvAccessibility, kindLabel: "TV z udogodnieniami")
        #expect(LiveSportChannels.channel(for: a11y) == nil)
        let archive = SearchSource(providerId: "fandom-archive", sourceId: "TVP Sport", name: "TVP Sport (Archiwum)", kind: .archive, kindLabel: "Archiwum")
        #expect(LiveSportChannels.channel(for: archive) == nil)
        let plain = SearchSource(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1", kind: .tv, kindLabel: "Telewizja")
        #expect(LiveSportChannels.channel(for: plain) == nil)
    }

    @Test func liveListMatchesChannelByIdThenName() throws {
        let live: LiveSport = try fixtureResult("live_sport.json")
        let tvpSport = try #require(LiveSportChannels.channel(for: SportStations.tvpSport, kind: .tv))
        #expect(live.station(for: tvpSport)?.id == SportStations.tvpSport.id)
        #expect(live.days(for: tvpSport) == [day("2026-12-08"), day("2026-12-09")])
        #expect(live.items(for: tvpSport).map(\.title) == ["Piłka nożna: Liga Narodów", "Piłka nożna: Liga Mistrzów"])
        #expect(live.items(for: tvpSport, day: day("2026-12-09")).map(\.title) == ["Piłka nożna: Liga Mistrzów"])

        // Inny dostawca, ta sama nazwa (np. strumień TVP Sport) — dopasowanie po nazwie.
        let byName = LiveSportChannel(id: StationID(providerId: "tvp-vod-live", sourceId: "sport"), name: "tvp sport ")
        #expect(live.days(for: byName) == [day("2026-12-08"), day("2026-12-09")])

        let eurosport = try #require(LiveSportChannels.channel(for: SportStations.eurosport, kind: .tv))
        #expect(live.station(for: eurosport) == nil)
        #expect(live.days(for: eurosport).isEmpty && live.items(for: eurosport).isEmpty)

        // Wynik wyszukiwania na żywo: ten sam dzień i godzina rozpoczęcia.
        var match = scheduleItem(start: "20:45", title: "Liga Mistrzów")
        match.day = day("2026-12-09")
        #expect(live.isLive(match, on: tvpSport))
        var other = match
        other.start = time("23:00")
        #expect(!live.isLive(other, on: tvpSport))
        var otherDay = match
        otherDay.day = day("2026-12-10")
        #expect(!live.isLive(otherDay, on: tvpSport))
        var noStart = match
        noStart.start = nil
        #expect(!live.isLive(noStart, on: tvpSport))
    }

    @Test func newTexts() {
        #expect(UIText.liveOnlyChannelHint == "Ogranicz kanał do transmisji oznaczonych jako na żywo w Teleman.pl")
        #expect(UIText.noLiveForChannel == "Brak transmisji na żywo dla wybranego kanału.")
        #expect(UIText.noLiveForChannelAndDay == "Brak transmisji na żywo dla wybranego kanału i dnia.")
        #expect(UIText.noLiveSearchResults == "Brak transmisji na żywo wśród wyników tego kanału.")
        #expect(UIText.noLiveSearchResultsForDay == "Brak transmisji na żywo wśród wyników tego kanału i dnia.")
        #expect(UIText.liveBroadcastsFetched(3) == "Pobrano transmisje na żywo: 3.")
        #expect(LiveSportChannels.toggleFocusID == SportStations.toggleID)
    }
}

@MainActor
@Suite("Kanały sportowe: przełącznik na żywo przy kanale (dni i programy)")
struct LiveSportChannelScreenTests {
    @Test func toggleOnlyAtSportChannels() {
        let env = TestEnvironment()
        #expect(StationDaysModel(kind: .tv, station: SportStations.tvpSport, context: env.context).showsLiveToggle)
        #expect(!StationDaysModel(kind: .tv, station: Stations.tvp1, context: env.context).showsLiveToggle)
        #expect(!StationDaysModel(kind: .radio, station: Stations.jedynka, context: env.context).showsLiveToggle)
        let sportList = ProgramListModel(source: .schedule(kind: .tv, station: SportStations.tvpSport, day: fixtureToday), context: env.context)
        #expect(sportList.showsLiveToggle)
        let plainList = ProgramListModel(source: .schedule(kind: .tv, station: Stations.tvp1, day: fixtureToday), context: env.context)
        #expect(!plainList.showsLiveToggle)
        #expect(plainList.rowFocusIDs.isEmpty)
        let category = ProgramListModel(
            source: .category(categoryId: "sport", station: SportStations.tvpSport, day: fixtureToday, liveOnly: false),
            context: env.context
        )
        #expect(!category.showsLiveToggle, "kategoria Sport ma własny przełącznik na liście stacji")
    }

    @Test func daysToggleOnOffSharedWithCategory() async {
        let env = TestEnvironment()
        let model = StationDaysModel(kind: .tv, station: SportStations.tvpSport, context: env.context)
        await model.loadIfNeeded()
        #expect(model.dayRows.count == 14)
        #expect(env.texts == ["Wczytano 14 dni."])
        #expect(model.rowFocusIDs.first == SportStations.toggleID)
        // Przełącznik, przycisk „Pokaż wcześniejsze dni” i 14 dni.
        #expect(model.rowFocusIDs.dropFirst().first == EarlierDays.buttonFocusID)
        #expect(model.rowFocusIDs.count == 16)
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")

        await model.setLiveOnly(true)
        #expect(model.liveOnly && model.isLiveActive)
        #expect(env.texts.last == "Pobrano transmisje na żywo: 2.")
        #expect(model.dayRows.map(\.day) == [day("2026-12-08"), day("2026-12-09")])
        #expect(model.liveEmptyText == nil)
        // Jeden filtr w aplikacji: ten sam stan w kategorii Sport.
        let categories = CategoryBrowserModel(context: env.context)
        #expect(categories.liveOnly)
        #expect(categories.liveSport.value?.count == 3)

        await model.setLiveOnly(false)
        #expect(!model.liveOnly && !model.isLiveActive)
        #expect(!categories.liveOnly)
        #expect(env.texts.last == "Wyłączono filtr programów sportowych na żywo.")
        #expect(model.dayRows.count == 14)
        #expect(await env.mock.callCount(of: .daysForSource) == 1, "dni stacji już były")
    }

    @Test func channelWithoutBroadcastsShowsMessage() async {
        let env = TestEnvironment()
        let model = StationDaysModel(kind: .tv, station: SportStations.eurosport, context: env.context)
        await model.loadIfNeeded()
        await model.setLiveOnly(true)
        #expect(model.isLiveActive)
        #expect(model.dayRows.isEmpty)
        #expect(model.liveEmptyText == "Brak transmisji na żywo dla wybranego kanału.")
        #expect(env.texts.last == "Brak transmisji na żywo dla wybranego kanału.")
        #expect(model.preferredFocusRowID == SportStations.toggleID)
        #expect(model.rowFocusIDs == [SportStations.toggleID])
    }

    @Test func toggleErrorTurnsBackAndKeepsDays() async {
        let env = TestEnvironment()
        let model = StationDaysModel(kind: .tv, station: SportStations.tvpSport, context: env.context)
        await model.loadIfNeeded()
        await env.mock.enqueue(.liveSport, .fixture("error--network.json"))
        await model.setLiveOnly(true)
        #expect(!model.liveOnly && !model.isLiveActive)
        #expect(env.context.liveSportFilter.broadcasts.phase == .idle)
        #expect(env.texts.last == "Błąd: Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.")
        #expect(model.dayRows.count == 14)
    }

    @Test func entryWithActiveFilterUsesBroadcastDays() async {
        let env = TestEnvironment()
        await env.context.liveSportFilter.setOn(true, announcesResult: false)
        let model = StationDaysModel(kind: .tv, station: SportStations.polsatSport, context: env.context)
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        #expect(model.dayRows.map(\.day) == [day("2026-12-08")])
        #expect(env.texts == ["Wczytano 1 dzień."], "wejście ogłasza listę raz, bez pobierania dni stacji")
        #expect(await env.mock.callCount(of: .daysForSource) == 0)

        // „Odśwież” z filtrem: lista transmisji od nowa (wymuszona).
        await model.load(forceRefresh: true)
        let flags = await env.mock.calls(of: .liveSport).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(false), .bool(true)])
        #expect(env.texts.last == "Pobrano transmisje na żywo: 1.")

        // Wyłączenie: dni stacji dopiero teraz.
        await model.setLiveOnly(false)
        #expect(await env.mock.callCount(of: .daysForSource) == 1)
        #expect(model.dayRows.count == 14)
    }

    @Test func programListLiveSliceAndDetails() async throws {
        let env = TestEnvironment()
        let list = ProgramListModel(source: .schedule(kind: .tv, station: SportStations.tvpSport, day: day("2026-12-09")), context: env.context)
        await list.loadIfNeeded()
        #expect(!list.showsLiveOnly)
        #expect(await env.mock.callCount(of: .getSchedule) == 1)

        await list.setLiveOnly(true)
        #expect(list.showsLiveOnly)
        #expect(list.rows.map(\.item.title) == ["Piłka nożna: Liga Mistrzów"])
        #expect(env.texts.last == "Pobrano transmisje na żywo: 1.")
        #expect(list.rowFocusIDs.first == SportStations.toggleID)
        #expect(await env.mock.callCount(of: .getSchedule) == 1, "wycinek listy transmisji bez mostu")
        let row = try #require(list.rows.first)
        let details = list.makeDetails(for: row)
        #expect(details.source == .category(item: row.item), "opis jak w kategorii Sport z filtrem")

        await list.setLiveOnly(false)
        #expect(!list.showsLiveOnly)
        #expect(await env.mock.callCount(of: .getSchedule) == 2)
        #expect(env.texts.contains("Wyłączono filtr programów sportowych na żywo."))
        #expect(env.texts.last?.hasPrefix("Wczytano") == true, "po wyłączeniu — zwykła ramówka z ogłoszeniem liczby")
        let normal = try #require(list.rows.first)
        if case .schedule(let kind, _) = list.makeDetails(for: normal).source {
            #expect(kind == .tv)
        } else {
            Issue.record("bez filtra — szczegóły ramówki zakładki")
        }
    }

    @Test func programListEmptyDayAndStaleReload() async {
        let env = TestEnvironment()
        await env.context.liveSportFilter.setOn(true, announcesResult: false)
        let empty = ProgramListModel(source: .schedule(kind: .tv, station: SportStations.tvpSport, day: day("2026-12-10")), context: env.context)
        await empty.loadIfNeeded()
        #expect(empty.state == .empty(message: "Brak transmisji na żywo dla wybranego kanału i dnia."))
        #expect(env.texts.last == "Brak transmisji na żywo dla wybranego kanału i dnia.")
        #expect(empty.preferredFocusRowID == SportStations.toggleID)

        // Filtr wyłączony w innym miejscu (wspólny): powrót na ekran wczytuje zwykłą ramówkę.
        await env.context.liveSportFilter.setOn(false, announcesResult: false)
        await empty.loadIfNeeded()
        #expect(!empty.showsLiveOnly)
        #expect(await env.mock.callCount(of: .getSchedule) == 1)
        await empty.loadIfNeeded()
        #expect(await env.mock.callCount(of: .getSchedule) == 1, "bez zmian filtra — bez ponownego wczytania")
    }

    @Test func favoritesTvStationUsesTelemanBroadcasts() async {
        let env = TestEnvironment()
        let favorite = Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"TVP-Sport"}"#, name: "TV: TVP Sport",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-Sport", name: "TVP Sport")
        )
        let days = StationDaysModel(kind: .favorites, station: favorite, context: env.context)
        #expect(days.showsLiveToggle)
        await days.loadIfNeeded()
        await days.setLiveOnly(true)
        #expect(days.dayRows.map(\.day) == [day("2026-12-08"), day("2026-12-09")])
        let list = ProgramListModel(source: .schedule(kind: .favorites, station: favorite, day: fixtureToday), context: env.context)
        await list.loadIfNeeded()
        #expect(list.rows.map(\.item.title) == ["Piłka nożna: Liga Narodów"])
    }
}

@MainActor
@Suite("Kanały sportowe: przełącznik na żywo w wynikach wyszukiwania")
struct LiveSportSearchTests {
    private func searchSport(_ env: TestEnvironment) async throws -> (SearchModel, SearchSource, SearchSource) {
        let model = SearchModel(context: env.context)
        await env.mock.enqueue(.search, .fixture("search--sport.json"))
        model.query = "mistrzów"
        await model.search()
        let results = try #require(model.results)
        let sport = try #require(results.sources.first { $0.sourceId == "TVP-Sport" })
        let polsat = try #require(results.sources.first { $0.sourceId == "Polsat" })
        return (model, sport, polsat)
    }

    @Test func daysOfSportSourceWithLiveResults() async throws {
        let env = TestEnvironment()
        let (search, sport, polsat) = try await searchSport(env)
        #expect(!search.makeSourceDays(polsat).showsLiveToggle)
        let days = search.makeSourceDays(sport)
        #expect(days.showsLiveToggle)
        await days.appeared()
        #expect(days.dayRows.map(\.day) == [day("2026-12-08"), day("2026-12-09")])
        #expect(days.rowFocusIDs.first == SportStations.toggleID)
        #expect(await env.mock.callCount(of: .searchSchedule) == 0, "bez filtra ekran niczego nie wczytuje")

        await days.setLiveOnly(true)
        #expect(days.isLiveActive)
        #expect(days.dayRows.map(\.day) == [day("2026-12-09")], "tylko dzień z transmisją wśród wyników")
        #expect(env.texts.last == "Pobrano transmisje na żywo: 1.")
        #expect(days.preferredFocusRowID == "dzien:2026-12-09")

        // Wyniki dnia z filtrem: tylko pozycja z listy transmisji.
        let list = try #require(days.makeProgramList(day: day("2026-12-09")))
        #expect(list.showsLiveToggle)
        await list.loadIfNeeded()
        #expect(list.rows.map(\.item.title) == ["Piłka nożna: Liga Mistrzów"])
        let todayList = try #require(days.makeProgramList(day: fixtureToday))
        await todayList.loadIfNeeded()
        #expect(todayList.state == .empty(message: "Brak transmisji na żywo wśród wyników tego kanału i dnia."))

        await days.setLiveOnly(false)
        #expect(!days.isLiveActive)
        #expect(days.dayRows.count == 2)
        #expect(env.texts.last == "Wyłączono filtr programów sportowych na żywo.")
    }

    @Test func sportSourceWithoutLiveResults() async throws {
        let env = TestEnvironment()
        let (search, sport, _) = try await searchSport(env)
        await env.mock.enqueue(.liveSport, try .result(LiveSport(
            today: fixtureToday, sources: [], items: [],
            statusText: "Pobrano transmisje na żywo: 0.", emptyMessage: "Teleman.pl nie zwrócił transmisji na żywo."
        )))
        let days = search.makeSourceDays(sport)
        await days.setLiveOnly(true)
        #expect(days.isLiveActive)
        #expect(days.dayRows.isEmpty)
        #expect(days.liveEmptyText == "Brak transmisji na żywo wśród wyników tego kanału.")
        #expect(env.texts.last == "Brak transmisji na żywo wśród wyników tego kanału.")
        #expect(days.preferredFocusRowID == SportStations.toggleID)
    }

    @Test func entryWithActiveFilterComputesOnce() async throws {
        let env = TestEnvironment()
        let (search, sport, _) = try await searchSport(env)
        await env.context.liveSportFilter.setOn(true, announcesResult: false)
        let days = search.makeSourceDays(sport)
        await days.appeared()
        await days.appeared()
        #expect(days.dayRows.map(\.day) == [day("2026-12-09")])
        #expect(env.texts.last == "Wczytano 1 dzień.")
        #expect(await env.mock.callCount(of: .searchSchedule) == 2, "dwa dni z wynikami, liczone raz")
    }
}

/// Kanał z przełącznikiem „Pokaż tylko programy na żywo” to kanał z kategorii Sport
/// Teleman.pl, a „sport” w nazwie zostaje tylko jako cichy zapas bez listy stacji kategorii.
/// Dane: kategoria „Sportowe” odczytana z mostu: 25 stacji ze słowem „sport” i 5 bez niego.
enum SportCategoryData {
    static func teleman(_ name: String) -> Station {
        Station(providerId: "teleman", sourceId: name.replacingOccurrences(of: " ", with: "-"), name: name, isFavorite: false)
    }

    /// Pięć stacji kategorii Sport bez „sport” w nazwie — z przełącznikiem.
    static let withoutSportInName = ["CANAL+ Extra 1", "CANAL+ Extra 2", "CANAL+ Extra 3", "CANAL+ Extra 4", "Extreme Channel"]

    /// Kanały z transmisjami na żywo spoza kategorii — bez przełącznika.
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
@Suite("Kanały sportowe: reguła według kategorii Sport")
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
@Suite("Kanały sportowe: lista stacji kategorii Sport w filtrze aplikacji")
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
