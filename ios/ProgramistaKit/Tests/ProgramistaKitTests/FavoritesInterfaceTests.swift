import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 8: logika zakładki Ulubione bez SwiftUI — sekcje Radio i Telewizja, usuwanie
/// stacji (każda droga woła `FavoritesModel.remove`), fokus VoiceOver po zmianie listy,
/// tryb edycji, widok „wg dni”, teksty. Krok 17: wiersze bez prefiksu rodzaju, bez
/// przycisku nad listą i klawisza Delete.
@MainActor
@Suite("Zakładka Ulubione")
struct FavoritesInterfaceTests {
    static let radioID = "ulubiona:radio/polskieradio/jedynka"
    static let tvID = "ulubiona:tv/teleman/TVP-1"

    static func removedTvp1() throws -> MockResponse {
        try .result(FavoriteChange(
            changed: true, isFavorite: false, message: "Usunięto z ulubionych: TV: TVP 1",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-1"), count: 0
        ))
    }

    // MARK: teksty

    @Test func textsAreLiteralShortAndReadable() {
        #expect(FavoritesText.remove == "Usuń z ulubionych")
        #expect(FavoritesText.sectionTitle(.radio) == "Radio")
        #expect(FavoritesText.sectionTitle(.tv) == "Telewizja")
        #expect(FavoritesText.empty == "Brak ulubionych stacji.")
        #expect(FavoritesText.editModeRowLabel("TVP 1") == "Usuń, TVP 1")
        for text in [FavoritesText.emptyHint] {
            #expect(!TranscriptText.containsEmoji(text), "\(text)")
            #expect(!text.contains("/"), "ukośnik byłby czytany na głos: \(text)")
            #expect(text.count <= TranscriptText.longLabelThreshold, "za długi tekst: \(text)")
        }
    }

    // MARK: lista

    @Test func sectionsWithoutKindPrefixAndStableIdentifiers() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.loadIfNeeded()
        #expect(model.title == "Ulubione")
        #expect(model.sections.map(\.title) == ["Radio", "Telewizja"])
        // Krok 17: rodzaj podaje nagłówek sekcji, wiersz ma samą nazwę (punkt 50).
        #expect(model.sections.map { $0.rows.map(\.accessibilityLabel) } == [
            ["Polskie Radio Jedynka"], ["TVP 1"],
        ])
        #expect(model.sections.map { $0.rows.map(\.name) } == [["Polskie Radio Jedynka"], ["TVP 1"]])
        // Stacja zachowuje pełną nazwę: tytuły dalszych ekranów i ogłoszenie po usunięciu.
        #expect(model.displayedStations.map(\.name) == ["Radio: Polskie Radio Jedynka", "TV: TVP 1"])
        #expect(model.sections == FavoriteRows.sections(model.browser.stations.value ?? []))
        #expect(model.rowFocusIDs == [Self.radioID, Self.tvID])
        #expect(model.preferredFocusRowID == Self.radioID)
        #expect(model.canEdit)
        #expect(!model.showsEmptyMessage)
        #expect(!model.isCurrentListLoading)
        #expect(env.texts == ["Wczytano 2 stacje."])
    }

    @Test func removalAnnouncesAndMovesFocusToNeighbourThenToEmptyMessage() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.load()
        env.announcer.removeAll()
        let token = model.focusSettleToken

        let radio = try #require(model.displayedStations.first)
        await model.remove(radio)
        #expect(env.texts == ["Usunięto z ulubionych: Polskie Radio Jedynka"], "krok 20: bez przedrostka rodzaju")
        #expect(model.rowFocusIDs == [Self.tvID])
        #expect(model.focusAfterRemoval == Self.tvID)
        #expect(model.preferredFocusRowID == Self.tvID)
        #expect(model.focusSettleToken != token, "zmiana listy przestawia fokus")
        #expect(env.context.favoritesRevision == 1)

        await env.mock.enqueue(.favoriteRemove, try Self.removedTvp1())
        let tv = try #require(model.displayedStations.first)
        await model.remove(tv)
        #expect(env.texts.last == "Usunięto z ulubionych: TVP 1", "krok 20: bez przedrostka rodzaju")
        #expect(model.browser.stations == .empty(message: "Brak ulubionych stacji."))
        #expect(model.showsEmptyMessage)
        #expect(model.rowFocusIDs == [FavoriteRows.emptyFocusID])
        #expect(model.preferredFocusRowID == FavoriteRows.emptyFocusID)
        #expect(!model.canEdit)
    }

    @Test func removingLastRowFocusesPreviousOne() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.load()
        await env.mock.enqueue(.favoriteRemove, try Self.removedTvp1())
        let tv = try #require(model.displayedStations.last)
        await model.remove(tv)
        #expect(model.rowFocusIDs == [Self.radioID])
        #expect(model.preferredFocusRowID == Self.radioID)
    }

    @Test func failedRemovalKeepsRowAndFocus() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.load()
        env.announcer.removeAll()
        await env.mock.enqueue(.favoriteRemove, .fixture("error--storage.json"))
        let radio = try #require(model.displayedStations.first)
        await model.remove(radio)
        #expect(model.rowFocusIDs == [Self.radioID, Self.tvID])
        #expect(model.focusAfterRemoval == nil)
        #expect(env.texts.count == 1)
        #expect(env.texts.first?.hasPrefix("Błąd: ") == true)
        #expect(env.context.favoritesRevision == 0)
    }

    @Test func returnFocusOnOpenedStationAndByDayView() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.load()
        let tv = try #require(model.displayedStations.last)
        model.browser.selectedStationID = tv.id
        #expect(model.preferredFocusRowID == Self.tvID, "po powrocie z dni stacji fokus na otwieranej stacji")

        model.browser.viewMode = .byDay
        #expect(!model.canEdit)
        // Krok 28: przycisk „Pokaż wcześniejsze dni” przed dniami; fokus po wejściu na pierwszym dniu.
        #expect(model.rowFocusIDs.first == EarlierDays.buttonFocusID)
        #expect(model.rowFocusIDs.dropFirst().first == "dzien:2026-12-08")
        #expect(model.rowFocusIDs.count == 15)
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")
    }

    @Test func editModeOffsetsRemoveStationsOfSection() async throws {
        let env = TestEnvironment()
        let model = FavoritesModel(context: env.context)
        await model.browser.load()
        let television = try #require(model.sections.last)
        #expect(FavoriteRows.stations(at: IndexSet([0, 5]), in: television).map(\.name) == ["TV: TVP 1"])
        await env.mock.enqueue(.favoriteRemove, try Self.removedTvp1())
        await model.remove(at: IndexSet(integer: 0), in: television)
        #expect(model.sections.map(\.title) == ["Radio"])
        #expect(await env.mock.callCount(of: .favoriteRemove) == 1)
    }

    @Test func rowHelpersWithoutFavoriteEntryAndMixedOrder() {
        let radio = Station(providerId: "favorites", sourceId: "r", name: "Radio: Radio 357")
        let tv = Station(providerId: "favorites", sourceId: "t", name: "TV: TVP 2")
        let radio2 = Station(providerId: "favorites", sourceId: "r2", name: "Radio: Polskie Radio Dwójka")
        #expect(FavoriteRows.focusID(radio) == "stacja:favorites/r")
        let sections = FavoriteRows.sections([radio, tv, radio2])
        #expect(sections.map(\.title) == ["Radio", "Telewizja"])
        let displayed = FavoriteRows.displayed(sections)
        #expect(displayed.map(\.name) == ["Radio: Radio 357", "Radio: Polskie Radio Dwójka", "TV: TVP 2"])
        #expect(sections.flatMap { $0.rows.map(\.name) } == ["Radio 357", "Polskie Radio Dwójka", "TVP 2"])
        #expect(FavoriteRows.displayName(Station(providerId: "teleman", sourceId: "x", name: "TVP Info")) == "TVP Info")
        // Sąsiad w kolejności na ekranie (z sekcji Radio do sekcji Telewizja).
        #expect(FavoriteRows.focusAfterRemoving(radio2, from: displayed) == "stacja:favorites/t")
        #expect(FavoriteRows.focusAfterRemoving(tv, from: displayed) == "stacja:favorites/r2")
        #expect(FavoriteRows.focusAfterRemoving(tv, from: [tv]) == FavoriteRows.emptyFocusID)
        #expect(FavoriteRows.focusAfterRemoving(tv, from: []) == FavoriteRows.emptyFocusID)
    }

    // MARK: widok „wg dni”

    @Test func dayStationsOfFavoritesWithRemoval() async throws {
        let env = TestEnvironment()
        let favorites: SourceList = try fixtureResult("list_sources--favorites.json")
        await env.mock.enqueue(.sourcesForDay, try .result(DayStations(
            kind: .favorites, day: fixtureToday, today: fixtureToday, sources: favorites.sources
        )))
        let model = FavoritesModel(context: env.context).makeDayStations(for: fixtureToday)
        #expect(model.title == "Dziś, wtorek, 8 grudnia")
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .sourcesForDay) == 1)
        #expect(await env.mock.calls(of: .sourcesForDay).first?.arguments["kind"] == .string("favorites"))
        #expect(env.texts == ["Wczytano 2 stacje."])
        #expect(model.sections.map(\.title) == ["Radio", "Telewizja"])
        #expect(model.rowFocusIDs == [Self.radioID, Self.tvID])
        #expect(model.preferredFocusRowID == Self.radioID)

        let tv = favorites.sources[1]
        let list = model.makeProgramList(station: tv)
        #expect(list.source == .schedule(kind: .favorites, station: tv, day: fixtureToday))
        model.selectedStationID = tv.id
        #expect(model.preferredFocusRowID == Self.tvID)
        #expect(model.sections.map { $0.rows.map(\.name) } == [["Polskie Radio Jedynka"], ["TVP 1"]])

        env.announcer.removeAll()
        await model.remove(favorites.sources[0])
        #expect(env.texts == ["Usunięto z ulubionych: Polskie Radio Jedynka"], "krok 20: bez przedrostka rodzaju")
        #expect(model.rowFocusIDs == [Self.tvID])
        #expect(env.context.favoritesRevision == 1)
    }

    @Test func emptyDayStationsShowFavoritesMessage() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.sourcesForDay, try .result(DayStations(
            kind: .favorites, day: fixtureToday, today: fixtureToday, sources: []
        )))
        let model = FavoriteDayStationsModel(day: fixtureToday, context: env.context)
        await model.load()
        #expect(model.stations == .empty(message: "Brak ulubionych stacji."))
        #expect(model.showsEmptyMessage)
        #expect(env.texts == ["Brak ulubionych stacji."])
        #expect(model.rowFocusIDs == [FavoriteRows.emptyFocusID])
        #expect(model.preferredFocusRowID == nil, "pusta lista przy wejściu: fokus zostaje na tytule")
    }
}
