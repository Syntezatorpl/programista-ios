import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Krok 8: Ulubione, „Teraz w TV” i widok „wg kategorii” na prawdziwym moście — te same
/// modele, które rysuje interfejs (`FavoritesModel`, `FavoriteDayStationsModel`,
/// `NowTvModel`, `CategoryScreensModel`). Błędy serwisów nie wywracają testu (`Live`),
/// błędy aplikacji — tak.
///
/// Nazwa klasy zaczyna się od „Tv…”, a nie jak plik od „Favorites…”: XCTest wykonuje klasy
/// w kolejności nazw, a ta ma iść po `PythonBackendIntegrationTests` (start Pythona, pobranie
/// paczek dostawców) i `ScheduleScreensIntegrationTests`. W `--tylko-testy` skryptu
/// `ios/ci/lokalnie.sh`: `ProgramistaTests/TvFavoritesScreensIntegrationTests`.
final class TvFavoritesScreensIntegrationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    /// Zakładka Ulubione: dodanie stacji w Telewizji, stacja z prefiksem „TV: ” w sekcji (wiersz od kroku 17 bez prefiksu)
    /// Telewizja, dni i programy ulubionej, widok „wg dni”, usunięcie z ogłoszeniem.
    @MainActor
    func test40_favoritesTabAddBrowseRemove() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let tv = ScheduleBrowserModel(kind: .tv, context: context)
        await tv.loadIfNeeded()
        if let error = tv.stations.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("Telewizja: serwis niedostępny: \(error.message)")
            }
            XCTFail("Telewizja: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        let preferred = ["tvp 1", "tvp 2", "polsat", "tvn"]
        let notFavorite: [Station] = (tv.stations.value ?? []).filter { !Live.isKnownBroken($0) && $0.isFavorite != true }
        let candidates: [Station] = notFavorite.sorted { first, second in
            let firstRank = preferred.firstIndex(of: first.name.lowercased()) ?? Int.max
            let secondRank = preferred.firstIndex(of: second.name.lowercased()) ?? Int.max
            return firstRank < secondRank
        }
        let station = try XCTUnwrap(candidates.first, "stacja TV, której nie ma w ulubionych")

        await tv.toggleFavorite(station)
        XCTAssertEqual(tv.stations.value?.first { $0.id == station.id }?.isFavorite, true, "dodana do ulubionych")

        let favorites = FavoritesModel(context: context)
        await favorites.browser.loadIfNeeded()
        if let error = favorites.browser.stations.error {
            XCTFail("Ulubione: \(error.code) \(error.message)")
            return
        }
        let name = "TV: \(station.name)"
        let favorite = try XCTUnwrap(favorites.displayedStations.first { $0.name == name }, "„\(name)” na liście ulubionych")
        let section = try XCTUnwrap(favorites.sections.first { $0.rows.contains { $0.station.id == favorite.id } })
        XCTAssertEqual(section.title, "Telewizja")
        XCTAssertEqual(section.rows.first { $0.station.id == favorite.id }?.name, station.name, "wiersz bez prefiksu rodzaju (krok 17)")
        XCTAssertEqual(FavoriteRows.focusID(favorite), "ulubiona:tv/\(station.providerId)/\(station.sourceId)")
        TestLog.note("EKRAN", "ulubione: \(favorites.sections.map { "\($0.title): \($0.rows.map(\.accessibilityLabel))" })")

        // Dni i programy ulubionej (wspólna przeglądarka).
        let days = favorites.browser.makeStationDays(for: favorite)
        await days.loadIfNeeded()
        var firstDay: CalendarDay?
        if let error = days.days.error {
            if !Live.isServiceSide(error) {
                XCTFail("dni ulubionej: \(error.code) \(error.message)")
            }
        } else if let day = days.preferredFocusDay {
            firstDay = day
            let list = days.makeProgramList(day: day)
            await list.loadIfNeeded()
            if let error = list.state.error, !Live.isServiceSide(error) {
                XCTFail("programy ulubionej: \(error.code) \(error.message)")
            }
            TestLog.note("EKRAN", "ulubione: \(list.title): \(list.rows.count) programów")
        }

        // Widok „wg dni”: ulubiona jest wśród stacji dnia.
        if let day = firstDay ?? favorites.browser.dayRows.first?.day {
            let dayStations = favorites.makeDayStations(for: day)
            await dayStations.loadIfNeeded()
            if let error = dayStations.stations.error {
                if !Live.isServiceSide(error) {
                    XCTFail("ulubione wg dni: \(error.code) \(error.message)")
                }
            } else {
                XCTAssertTrue(dayStations.displayedStations.contains { $0.id == favorite.id }, "„\(name)” w stacjach dnia \(day)")
            }
        }

        // Usunięcie z zakładki Ulubione: wiersz znika, ogłoszenie z nazwą, most nie ma wpisu.
        announcer.removeAll()
        await favorites.remove(favorite)
        XCTAssertFalse(favorites.displayedStations.contains { $0.id == favorite.id }, "usunięta z listy")
        // Krok 20 (decyzja właściciela): ogłoszenie w zakładce Ulubione bez prefiksu rodzaju —
        // „Usunięto z ulubionych: TVP 1”, nie „…: TV: TVP 1” (`FavoriteRows.displayName`,
        // komentarz przy `remove` w ScheduleBrowserModel.swift). Krok 26: oczekiwanie dopasowane
        // po pierwszym pełnym przebiegu na GitHubie (przebieg 48690973501).
        XCTAssertEqual(announcer.texts.first, "Usunięto z ulubionych: \(station.name)", "ogłoszenie bez prefiksu „TV: ” (krok 20)")
        let list = try await TestBackend.shared.favoritesList()
        XCTAssertFalse(list.favorites.contains { $0.kind == .tv && $0.stationID == station.id }, "usunięta w moście")
    }

    /// „Teraz w TV”: sekcje, licznik, fokus na nagłówku, szczegóły pierwszego programu.
    @MainActor
    func test41_nowTv() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let model = NowTvModel(context: context)
        let started = TestLog.now()
        await model.loadIfNeeded()
        TestLog.metric("teraz_w_tv_s", TestLog.now() - started)
        if let error = model.state.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("Teraz w TV: serwis niedostępny: \(error.message)")
            }
            XCTFail("Teraz w TV: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        TestLog.note("EKRAN", "teraz w TV: \(model.statusText); \(model.currentHeader); \(model.upcomingHeader); ogłoszenia: \(announcer.texts)")
        guard !model.rows.isEmpty else {
            XCTAssertNotNil(model.placeholderText, "pusta lista ma komunikat")
            return
        }
        XCTAssertTrue(model.statusText.hasPrefix("Załadowano programy:"), model.statusText)
        XCTAssertEqual(model.preferredFocusID, model.focusIDs.first)
        let row = try XCTUnwrap(model.rows.first)
        XCTAssertFalse(row.accessibilityLabel.isEmpty)
        let details = model.makeDetails(for: row)
        await details.loadIfNeeded()
        if let error = details.state.error, !Live.isServiceSide(error) {
            XCTFail("szczegóły Teraz w TV: \(error.code) \(error.message)")
        }
        TestLog.note("EKRAN", "teraz w TV: „\(row.accessibilityLabel)”, opis \(details.text.count) znaków")
    }

    /// Widok „wg kategorii”: kategorie, stacje kategorii, dni, programy; w kategorii Sport
    /// przełącznik „na żywo” (stacje i programy z transmisji) i jego wyłączenie.
    @MainActor
    func test42_categoriesAndLiveSport() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let screens = CategoryScreensModel(context: context)
        let started = TestLog.now()
        await screens.loadIfNeeded()
        TestLog.metric("kategorie_s", TestLog.now() - started)
        if let error = screens.categories.state.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("Kategorie: serwis niedostępny: \(error.message)")
            }
            XCTFail("Kategorie: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        let rows = screens.categoryRows(filter: "")
        XCTAssertFalse(rows.isEmpty, "kategorie")
        TestLog.note("EKRAN", "kategorie: \(rows.map(\.accessibilityLabel))")

        // Pierwsza kategoria: stacja → dni → programy.
        let first = try XCTUnwrap(rows.first?.category)
        let stations = screens.makeStations(category: first)
        let station = try XCTUnwrap(stations.stationRows(filter: "").first?.station, "stacje kategorii \(first.name)")
        let days = stations.makeDays(station: station)
        let day = try XCTUnwrap(days.dayRows.first?.day, "dni stacji \(station.name)")
        let list = days.makeProgramList(day: day)
        await list.loadIfNeeded()
        if let error = list.state.error, !Live.isServiceSide(error) {
            XCTFail("programy kategorii: \(error.code) \(error.message)")
        }
        TestLog.note("EKRAN", "kategorie: \(list.title): \(list.rows.count) programów")

        // Sport z filtrem na żywo.
        guard let sport = screens.category(id: "sport") else {
            throw XCTSkip("Teleman.pl nie zwrócił kategorii Sport")
        }
        let sportStations = screens.makeStations(category: sport)
        XCTAssertTrue(sportStations.showsLiveToggle)
        announcer.removeAll()
        await sportStations.setLiveOnly(true)
        guard sportStations.liveOnly else {
            // Błąd pobierania: przełącznik wrócił (jak desktop); serwis po stronie Teleman.pl.
            TestLog.note("SERWIS", "transmisje na żywo: \(announcer.texts)")
            return
        }
        TestLog.note("EKRAN", "sport na żywo: \(announcer.texts); stacje: \(sportStations.stationRows(filter: "").map(\.accessibilityLabel))")
        if let live = sportStations.stationRows(filter: "").first?.station {
            let liveDays = sportStations.makeDays(station: live)
            if let liveDay = liveDays.dayRows.first?.day {
                let liveList = liveDays.makeProgramList(day: liveDay)
                if case .category(_, _, _, let liveOnly) = liveList.source {
                    XCTAssertTrue(liveOnly, "programy z filtrem na żywo")
                }
                await liveList.loadIfNeeded()
                if let error = liveList.state.error, !Live.isServiceSide(error) {
                    XCTFail("transmisje na żywo: \(error.code) \(error.message)")
                }
            }
        }
        await sportStations.setLiveOnly(false)
        XCTAssertFalse(sportStations.liveOnly)
        XCTAssertEqual(announcer.texts.last, "Wyłączono filtr programów sportowych na żywo.")
    }
}
