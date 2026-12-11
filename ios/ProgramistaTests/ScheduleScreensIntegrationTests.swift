import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Krok 7: ekrany Telewizji i Radia na prawdziwym moście — te same modele, które rysuje
/// interfejs (`ScheduleBrowserModel` → `StationDaysModel` / `DayStationsModel` →
/// `ProgramListModel` → `ProgramDetailsModel`), w obu widokach: „wg kanałów”
/// i „wg dni”. Błędy serwisów nie wywracają testu (`Live`), błędy aplikacji — tak.
/// Klasa uruchamia się po `PythonBackendIntegrationTests` (kolejność nazw), więc
/// paczki dostawców są już pobrane.
final class ScheduleScreensIntegrationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test30_televisionBothViews() async throws {
        try await browseBothViews(kind: .tv, preferred: ["TVP 1", "TVP 2", "Polsat", "TVN"])
    }

    @MainActor
    func test31_radioBothViews() async throws {
        try await browseBothViews(kind: .radio, preferred: ["Polskie Radio Jedynka", "Polskie Radio Dwójka", "Radio 357"])
    }

    @MainActor
    private func browseBothViews(kind: ScheduleKind, preferred: [String]) async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let browser = ScheduleBrowserModel(kind: kind, context: context)
        let started = TestLog.now()
        await browser.loadIfNeeded()
        TestLog.metric("ekran_\(kind.rawValue)_listy_s", TestLog.now() - started)
        if let error = browser.stations.error ?? browser.days.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("\(kind.rawValue): serwis niedostępny: \(error.message)")
            }
            XCTFail("\(kind.rawValue): błąd aplikacji \(error.code): \(error.message)")
            return
        }
        XCTAssertFalse(browser.stationRows.isEmpty, "stacje \(kind.rawValue)")
        XCTAssertFalse(browser.dayRows.isEmpty, "dni \(kind.rawValue)")
        XCTAssertEqual(browser.dayRows.first?.accessibilityLabel.hasPrefix("Dziś, "), true, browser.dayRows.first?.accessibilityLabel ?? "-")
        TestLog.note("EKRAN", "\(kind.rawValue): \(browser.stationRows.count) stacji, \(browser.dayRows.count) dni; ogłoszenia: \(announcer.texts)")

        // wg kanałów: stacja → dni → programy → szczegóły.
        let lowered = preferred.map { $0.lowercased() }
        let candidates = (browser.stations.value ?? [])
            .filter { !Live.isKnownBroken($0) }
            .sorted { first, second in
                (lowered.firstIndex(of: first.name.lowercased()) ?? Int.max) < (lowered.firstIndex(of: second.name.lowercased()) ?? Int.max)
            }
        var byChannelDone = false
        var problems: [String] = []
        for station in candidates.prefix(6) {
            let days = browser.makeStationDays(for: station)
            await days.loadIfNeeded()
            if let error = days.days.error {
                if Live.isServiceSide(error) { problems.append("\(station.name): \(error.message)"); continue }
                XCTFail("dni \(station.name): \(error.code) \(error.message)")
                return
            }
            guard let day = days.preferredFocusDay else { problems.append("\(station.name): brak dni"); continue }
            let list = days.makeProgramList(day: day)
            await list.loadIfNeeded()
            if let error = list.state.error {
                if Live.isServiceSide(error) { problems.append("\(station.name): \(error.message)"); continue }
                XCTFail("programy \(station.name): \(error.code) \(error.message)")
                return
            }
            guard let row = list.rows.first(where: { $0.titleText.count >= 3 }) else {
                problems.append("\(station.name): pusta ramówka \(day)")
                continue
            }
            let details = list.makeDetails(for: row)
            await details.loadIfNeeded()
            if let error = details.state.error, !Live.isServiceSide(error) {
                XCTFail("szczegóły \(station.name): \(error.code) \(error.message)")
            }
            TestLog.note("EKRAN", "\(kind.rawValue) wg kanałów: \(list.title): \(list.rows.count) programów; pierwszy „\(row.accessibilityLabel)”; opis \(details.text.count) znaków")
            XCTAssertFalse(details.headerAccessibilityLabel.isEmpty)
            byChannelDone = true
            break
        }
        if !byChannelDone {
            throw XCTSkip("\(kind.rawValue) wg kanałów: żadna stacja nie zadziałała: \(problems.joined(separator: "; "))")
        }

        // wg dni: dziś → stacje dnia → programy pierwszej działającej stacji.
        browser.viewMode = .byDay
        let today = try XCTUnwrap(browser.dayRows.first?.day)
        let dayStations = browser.makeDayStations(for: today)
        await dayStations.loadIfNeeded()
        if let error = dayStations.stations.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("\(kind.rawValue) wg dni: serwis niedostępny: \(error.message)")
            }
            XCTFail("stacje dnia: \(error.code) \(error.message)")
            return
        }
        XCTAssertFalse(dayStations.stationRows.isEmpty, "stacje dnia \(today)")
        TestLog.note("EKRAN", "\(kind.rawValue) wg dni: \(dayStations.title): \(dayStations.stationRows.count) stacji")
        for row in dayStations.stationRows.filter({ !Live.isKnownBroken($0.station) }).prefix(4) {
            let list = dayStations.makeProgramList(station: row.station)
            await list.loadIfNeeded()
            if let error = list.state.error {
                if Live.isServiceSide(error) { continue }
                XCTFail("programy wg dni \(row.station.name): \(error.code) \(error.message)")
                return
            }
            TestLog.note("EKRAN", "\(kind.rawValue) wg dni: \(list.title): \(list.rows.count) programów")
            return
        }
        throw XCTSkip("\(kind.rawValue) wg dni: żadna stacja nie zadziałała")
    }
}
