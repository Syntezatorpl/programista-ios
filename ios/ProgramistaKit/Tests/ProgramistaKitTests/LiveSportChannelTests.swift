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
@Suite("Krok 18: reguła kanału sportowego i dopasowanie do listy transmisji")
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
@Suite("Krok 18: przełącznik na żywo przy kanale (dni i programy)")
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
        // Krok 28: przełącznik, przycisk „Pokaż wcześniejsze dni” i 14 dni.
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
@Suite("Krok 18: przełącznik na żywo w wynikach wyszukiwania")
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

@Suite("Krok 18: cecha przycisku z menu w transkrypcie")
struct MenuButtonTranscriptTests {
    @Test func menuButtonTraitHasName() {
        let more = TranscriptElement(label: "Więcej", traits: [.menuButton], area: .navigationBar)
        #expect(more.line == "Więcej — przycisk z menu")
        // Stan przed krokiem 18: obie cechy (VoiceOver na iOS 27: „przycisk, przycisk”).
        let both = TranscriptElement(label: "Więcej", traits: [.menuButton, .button], area: .navigationBar)
        #expect(both.line == "Więcej — przycisk, przycisk z menu")
        #expect(TranscriptTrait.menuButton.name == "przycisk z menu")
    }
}
