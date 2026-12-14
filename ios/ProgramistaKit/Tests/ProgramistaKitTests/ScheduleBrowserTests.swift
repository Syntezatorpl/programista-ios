import Foundation
import Observation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Przeglądarka ramówek")
struct ScheduleBrowserTests {
    @Test func loadsStationsAndDaysAndAnnouncesCurrentView() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        #expect(model.stations.phase == .idle)
        await model.load()
        #expect(model.stations.phase == .loaded)
        #expect(model.stationRows.map(\.accessibilityLabel) == ["Polsat", "Polsat Sport", "TVP 1", "TVP 2", "TVP Sport"])
        #expect(model.stationRows.first?.favoriteActionName == "Dodaj do ulubionych")
        #expect(model.dayRows.count == 14)
        #expect(model.dayRows.prefix(3).map(\.accessibilityLabel) == [
            "Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia", "czwartek, 10 grudnia",
        ])
        #expect(env.texts == ["Wczytano 5 stacji."])
        #expect(model.title == "Telewizja")
        let calls = await env.mock.calls.map(\.method).sorted()
        #expect(calls == ["list_days", "list_sources"])
    }

    @Test func byDayViewAnnouncesDays() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        model.viewMode = .byDay
        await model.load()
        #expect(env.texts == ["Wczytano 3 dni."])
        #expect(model.dayRows.map(\.accessibilityLabel) == ["Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia", "czwartek, 10 grudnia"])
        // „wg kategorii” tylko w Telewizji, jak w `TvTab` desktopu.
        #expect(model.availableViewModes.map(\.title) == ["wg kanałów", "wg dni"])
        let tv = ScheduleBrowserModel(kind: .tv, context: env.context)
        #expect(tv.availableViewModes.map(\.title) == ["wg kanałów", "wg dni", "wg kategorii"])
    }

    @Test func forceRefreshIsSentToBridge() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load(forceRefresh: true)
        let calls = await env.mock.calls
        #expect(calls.allSatisfy { $0.arguments["force_refresh"] == .bool(true) })
        await env.mock.clearCalls()
        await model.load()
        #expect(await env.mock.calls.allSatisfy { $0.arguments["force_refresh"] == .bool(false) })
    }

    @Test func stationFilterLikeDesktop() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        model.stationFilter = "  tvp  "
        #expect(model.filteredStations.map(\.name) == ["TVP 1", "TVP 2", "TVP Sport"])
        model.stationFilter = "SPORT"
        #expect(model.filteredStations.map(\.name) == ["Polsat Sport", "TVP Sport"])
        model.stationFilter = "polsat   sport"
        #expect(model.filteredStations.map(\.name) == ["Polsat Sport"])
        model.stationFilter = ""
        #expect(model.filteredStations.count == 5)

        let favorites = ScheduleBrowserModel(kind: .favorites, context: env.context)
        #expect(!favorites.supportsStationFilter)
        #expect(model.supportsStationFilter)
    }

    @Test func selectionSurvivesReloadOnlyIfStationStillExists() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        model.selectedStationID = Stations.tvp1.id
        model.selectedDay = day("2026-12-09")
        await model.load()
        #expect(model.selectedStationID == Stations.tvp1.id)
        #expect(model.selectedDay == day("2026-12-09"))

        await env.mock.enqueue(.listSources, try .result(SourceList(kind: .tv, sources: [Stations.tvp2])))
        await model.load()
        #expect(model.selectedStationID == nil)
        #expect(model.stationRows.map(\.accessibilityLabel) == ["TVP 2"])
    }

    @Test func toggleFavoriteUpdatesRowAnnouncesAndBumpsRevision() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        env.announcer.removeAll()
        let tvp1 = try #require(model.stations.value?.first { $0.id == Stations.tvp1.id })
        await model.toggleFavorite(tvp1)
        #expect(env.texts == ["Dodano do ulubionych: TVP 1"])
        let row = try #require(model.stationRows.first { $0.id == Stations.tvp1.id })
        #expect(row.accessibilityLabel == "TVP 1, ulubiona")
        #expect(row.favoriteActionName == "Usuń z ulubionych")
        #expect(env.context.favoritesRevision == 1)
        let call = try #require(await env.mock.calls(of: .favoriteAdd).first)
        #expect(call.arguments["kind"] == .string("tv"))
        #expect(call.arguments["source"]?["id"] == .string("TVP-1"))

        await env.mock.enqueue(.favoriteRemove, try .result(FavoriteChange(
            changed: true, isFavorite: false, message: "Usunięto z ulubionych: TVP 1",
            favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-1"), count: 0
        )))
        await model.toggleFavorite(row.station)
        #expect(env.texts.last == "Usunięto z ulubionych: TVP 1")
        #expect(model.stationRows.first { $0.id == Stations.tvp1.id }?.accessibilityLabel == "TVP 1")
        #expect(env.context.favoritesRevision == 2)
    }

    @Test func unchangedFavoriteUsesOwnMessage() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        await env.mock.enqueue(.favoriteAdd, .fixture("favorite_add--unchanged.json"))
        await model.toggleFavorite(Stations.jedynka)
        #expect(env.texts == ["Dodano do ulubionych: Polskie Radio Jedynka"])
        #expect(env.context.favoritesRevision == 0)
    }

    @Test func favoritesTabHasSectionsAndRemoval() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .favorites, context: env.context)
        await model.load()
        #expect(model.title == "Ulubione")
        #expect(!model.supportsFavorites)
        #expect(model.favoriteSections.map(\.title) == ["Radio", "Telewizja"])
        // Bez prefiksu rodzaju — podaje go nagłówek sekcji.
        #expect(model.favoriteSections.map { $0.rows.map(\.accessibilityLabel) } == [
            ["Polskie Radio Jedynka"], ["TVP 1"],
        ])
        #expect(model.stationRows.allSatisfy { $0.favoriteActionName == nil })
        env.announcer.removeAll()
        let radio = try #require(model.stations.value?.first)
        await model.removeFavorite(radio)
        #expect(env.texts == ["Usunięto z ulubionych: Polskie Radio Jedynka"], "bez przedrostka rodzaju")
        #expect(model.stationRows.map(\.accessibilityLabel) == ["TV: TVP 1"])
        #expect(await env.mock.callCount(of: .listDays) == 2)
        #expect(env.context.favoritesRevision == 1)
    }

    @Test func emptyFavoritesHaveMessage() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.listSources, try .result(SourceList(kind: .favorites, sources: [])))
        let model = ScheduleBrowserModel(kind: .favorites, context: env.context)
        await model.load()
        #expect(model.stations == .empty(message: "Brak ulubionych stacji."))
        #expect(env.texts == ["Brak ulubionych stacji."])
    }

    @Test func otherTabsFollowFavoriteChanges() async {
        let env = TestEnvironment()
        let tv = ScheduleBrowserModel(kind: .tv, context: env.context)
        let otherTv = ScheduleBrowserModel(kind: .tv, context: env.context)
        let favorites = ScheduleBrowserModel(kind: .favorites, context: env.context)
        await tv.load()
        await otherTv.load()
        await favorites.load()
        await tv.toggleFavorite(tv.stations.value![2])
        await env.mock.clearCalls()

        await otherTv.refreshIfNeeded()
        #expect(await env.mock.calls.map(\.method) == ["favorites_list"])
        #expect(otherTv.stations.value?.first { $0.id == Stations.tvp1.id }?.isFavorite == true)

        await favorites.refreshIfNeeded()
        #expect(await env.mock.callCount(of: .listSources) == 1)

        await env.mock.clearCalls()
        await otherTv.refreshIfNeeded()
        #expect(await env.mock.calls.isEmpty)
    }

    @Test func dataChangeReloadsWithForceAfterClearingCache() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        await model.load()
        await env.mock.clearCalls()
        env.announcer.removeAll()
        env.context.dataDidChange(cacheCleared: true)
        await model.refreshIfNeeded()
        let calls = await env.mock.calls
        #expect(calls.count == 2)
        #expect(calls.allSatisfy { $0.arguments["force_refresh"] == .bool(true) })
        #expect(env.texts.isEmpty)
        #expect(!env.context.forceRefreshAfterClear)
    }

    @Test func accessibilityListsNeedAnalysis() async {
        let env = TestEnvironment()
        await env.mock.setDefault(.listSources, .fixture("error--a11y_index_not_ready.json"))
        await env.mock.setDefault(.listDays, .fixture("error--a11y_index_not_ready.json"))
        let model = ScheduleBrowserModel(kind: .tvAccessibility, context: env.context)
        await model.load()
        #expect(model.needsAccessibilityAnalysis)
        #expect(model.stations.error?.code == .a11yIndexNotReady)
        #expect(env.texts == ["Błąd: Udogodnienia nie zostały jeszcze przeanalizowane. Najpierw uruchom analizę."])
        #expect(!model.supportsFavorites)
    }

    @Test func errorKeepsPreviousDataAndRetryWorks() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        let error = BridgeError(code: .network, message: "Brak połączenia z siecią.")
        await env.mock.enqueue(.listSources, .error(error))
        await model.load()
        #expect(model.stations.phase == .failed)
        #expect(model.stations.error == error)
        #expect(model.stations.value?.count == 5)
        #expect(env.texts.last == "Błąd: Brak połączenia z siecią.")
        await model.load()
        #expect(model.stations.phase == .loaded)
    }

    /// Pierwsze wczytanie bez sieci i każde
    /// „Spróbuj ponownie” z tym samym błędem ogłaszają „Błąd: …” — za każdym razem.
    /// W czasie ponownego wczytywania ekran pokazuje dalej błąd z „Spróbuj ponownie”.
    @Test func repeatedSameErrorIsAnnouncedEveryTime() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let error = BridgeError(code: .network, message: "Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.")
        await env.mock.setDefault(.listSources, .error(error))
        await model.loadIfNeeded()
        #expect(model.stations.phase == .failed)
        #expect(env.texts == ["Błąd: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem."])

        let gate = await env.mock.holdNext(.listSources)
        let retry = Task { await model.load() }
        await gate.waitForArrival()
        #expect(model.stations == .retrying(error, previous: nil), "przycisk „Spróbuj ponownie” zostaje na ekranie")
        #expect(model.stations.displayedError == error)
        await gate.open()
        await retry.value
        await model.load()
        #expect(model.stations.phase == .failed)
        #expect(env.texts == Array(repeating: "Błąd: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.", count: 3))
        #expect(env.announcer.announcements.allSatisfy { $0.kind == .failed && $0.priority == .high })
    }

    @Test func staleStationListIsIgnored() async throws {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await env.mock.enqueue(.listSources, try .result(SourceList(kind: .tv, sources: [Stations.tvp2])))
        let gate = await env.mock.holdNext(.listSources)
        let first = Task { await model.load() }
        await gate.waitForArrival()
        await model.load()
        #expect(model.stations.value?.count == 5)
        await gate.open()
        await first.value
        #expect(model.stations.value?.count == 5)
        #expect(env.texts == ["Wczytano 5 stacji."])
    }

    @Test func slowLoadAnnouncesStartThenResult() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let gate = await env.mock.holdNext(.listSources)
        let task = Task { await model.load() }
        await gate.waitForArrival()
        #expect(await waitUntil { env.texts.contains("Ładowanie listy kanałów…") })
        #expect(model.stations.isLoading)
        await gate.open()
        await task.value
        #expect(env.texts == ["Ładowanie listy kanałów…", "Wczytano 5 stacji."])
        #expect(env.announcer.announcements.first?.kind == .started)
        #expect(env.announcer.announcements.first?.priority == .low)
    }

    @Test func cancelledLoadReturnsToPreviousState() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let gate = await env.mock.holdNext(.listSources)
        let task = Task { await model.load() }
        await gate.waitForArrival()
        task.cancel()
        await gate.open()
        await task.value
        #expect(model.stations.phase == .idle)
        #expect(!env.texts.contains("Wczytano 5 stacji."))
    }

    @Test func stationDaysAndDayStations() async throws {
        let env = TestEnvironment()
        let days = ScheduleBrowserModel(kind: .radio, context: env.context).makeStationDays(for: Stations.radio357)
        await days.load()
        #expect(days.title == "Radio 357")
        #expect(days.dayRows.map(\.accessibilityLabel) == ["Dziś, wtorek, 8 grudnia", "Jutro, środa, 9 grudnia"])
        #expect(days.preferredFocusDay == fixtureToday)
        days.selectedDay = day("2026-12-09")
        #expect(days.preferredFocusDay == day("2026-12-09"))
        #expect(env.texts == ["Wczytano 2 dni."])

        let stations = DayStationsModel(kind: .radio, day: day("2026-12-10"), context: env.context)
        await stations.load()
        #expect(stations.title == "czwartek, 10 grudnia")
        #expect(stations.stationRows.map(\.accessibilityLabel) == ["Polskie Radio Dwójka", "Polskie Radio Jedynka"])
        #expect(env.texts.last == "Wczytano 2 stacje.")
        stations.stationFilter = "dwójka"
        #expect(stations.stationRows.count == 1)

        let list = stations.makeProgramList(station: Stations.jedynka)
        #expect(list.source == .schedule(kind: .radio, station: Stations.jedynka, day: day("2026-12-10")))
    }

    @Test func emptyStationDaysHaveMessage() async throws {
        let env = TestEnvironment()
        await env.mock.enqueue(.daysForSource, try .result(StationDays(kind: .radio, source: Stations.radio357, today: fixtureToday, days: [])))
        let model = StationDaysModel(kind: .radio, station: Stations.radio357, context: env.context)
        await model.load()
        #expect(model.days == .empty(message: "Brak dni."))
        #expect(env.texts == ["Brak dni."])
    }

    @Test func dayStationsToggleFavorite() async throws {
        let env = TestEnvironment()
        let model = DayStationsModel(kind: .tv, day: fixtureToday, context: env.context)
        await model.load()
        let tvp1 = try #require(model.stations.value?.first { $0.id == Stations.tvp1.id })
        await model.toggleFavorite(tvp1)
        #expect(model.stationRows.first { $0.id == Stations.tvp1.id }?.accessibilityLabel == "TVP 1, ulubiona")
    }

    @Test func modelsAreObservable() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let flag = ChangeFlag()
        withObservationTracking {
            _ = model.stations
        } onChange: {
            flag.set()
        }
        await model.load()
        #expect(flag.isSet)
    }
}

/// Flaga ustawiana z obserwacji (wołanej synchronicznie przy zmianie).
final class ChangeFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// Przeglądarka na ekranie: wczytanie przy pojawieniu się ekranu, ogłoszenia przy
/// ponownym wczytaniu po sprawdzeniu dostawców, tryby widoku i fokus VoiceOver.
@MainActor
@Suite("Przeglądarka ramówek: ekrany")
struct ScheduleBrowserScreenTests {
    @Test func loadIfNeededLoadsOnceThenOnlyRefreshesAfterChanges() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        await model.loadIfNeeded()
        #expect(model.stations.phase == .loaded)
        #expect(await env.mock.callCount(of: .listSources) == 1)
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .listSources) == 1, "powrót na ekran nie wczytuje ponownie")
        env.context.dataDidChange(cacheCleared: false)
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .listSources) == 2, "po zmianie danych — ponowne wczytanie")
        #expect(env.texts == ["Wczytano 3 stacje."], "ponowne wczytanie po zmianie danych jest ciche")
    }

    @Test func refreshDuringAnnouncedLoadAnnouncesResultOnce() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let gate = await env.mock.holdNext(.listSources)
        let first = Task { await model.load() }
        await gate.waitForArrival()
        #expect(await waitUntil { env.texts.contains(AnnouncementTexts.loadingStations) })
        // Sprawdzenie dostawców przy starcie skończyło się, zanim lista się wczytała.
        env.context.dataDidChange(cacheCleared: false)
        await model.refreshIfNeeded()
        await gate.open()
        await first.value
        #expect(env.texts == ["Ładowanie listy kanałów…", "Wczytano 5 stacji."])
        #expect(model.stationRows.count == 5)
    }

    @Test func refreshWithoutPendingLoadStaysSilent() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        env.announcer.removeAll()
        env.context.dataDidChange(cacheCleared: false)
        await model.refreshIfNeeded()
        #expect(env.texts.isEmpty)
    }

    @Test func byCategoryModeDoesNotAnnounceBrowserLists() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        model.viewMode = .byCategory
        await model.load()
        #expect(env.texts.isEmpty)
        #expect(model.preferredFocusRowID == nil)
        #expect(model.visibleRowFocusIDs.isEmpty)
    }

    @Test func focusIdentifiersFollowSelection() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        #expect(model.preferredFocusRowID == "stacja:teleman/Polsat")
        model.selectedStationID = Stations.tvp1.id
        #expect(model.preferredFocusRowID == "stacja:teleman/TVP-1")
        #expect(model.visibleRowFocusIDs.count == 5)
        model.viewMode = .byDay
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")
        model.selectedDay = day("2026-12-10")
        #expect(model.preferredFocusRowID == "dzien:2026-12-10")
        model.viewMode = .byChannel
        model.stationFilter = "polsat"
        #expect(model.preferredFocusRowID == "stacja:teleman/Polsat", "wybrana stacja odfiltrowana — pierwszy wiersz")
    }

    @Test func deeperScreensLoadOnlyOnFirstAppearance() async {
        let env = TestEnvironment()
        let days = StationDaysModel(kind: .tv, station: Stations.tvp1, context: env.context)
        await days.loadIfNeeded()
        await days.loadIfNeeded()
        #expect(await env.mock.callCount(of: .daysForSource) == 1)
        #expect(days.preferredFocusRowID == "dzien:2026-12-08")
        days.selectedDay = day("2026-12-09")
        #expect(days.preferredFocusRowID == "dzien:2026-12-09")
        // Przycisk „Pokaż wcześniejsze dni” przed 14 dniami (przykład: `can_load_earlier`).
        #expect(days.rowFocusIDs.count == 15)
        #expect(days.rowFocusIDs.first == EarlierDays.buttonFocusID)

        let stations = DayStationsModel(kind: .radio, day: day("2026-12-10"), context: env.context)
        await stations.loadIfNeeded()
        await stations.loadIfNeeded()
        #expect(await env.mock.callCount(of: .sourcesForDay) == 1)
        #expect(stations.preferredFocusRowID == "stacja:polskieradio/dwojka")
        #expect(stations.rowFocusIDs == ["stacja:polskieradio/dwojka", "stacja:polskieradio/jedynka"])

        let list = ProgramListModel(source: .schedule(kind: .tv, station: Stations.tvp1, day: fixtureToday), context: env.context)
        await list.loadIfNeeded()
        await list.loadIfNeeded()
        #expect(await env.mock.callCount(of: .getSchedule) == 1)
        #expect(list.rowFocusIDs.count == 4, "przycisk „Pokaż wcześniejsze programy” i 3 programy")
        #expect(list.rowFocusIDs.first == ProgramListModel.earlierButtonFocusID)

        let details = list.makeDetails(for: list.rows[0])
        await details.loadIfNeeded()
        await details.loadIfNeeded()
        #expect(await env.mock.callCount(of: .getDetails) == 1)
    }
}
